extends RefCounted
## 0.66: the Arena on the screen (playtest: "a segregated pretend fight on the phone... Rinse and
## repeat. ZERO effect on the real world"). Menu → Arena opens the setup sheet; Start builds a
## bout's world (sim/systems/arena.gd) and swaps it in for the real one, which is put aside whole
## with its map view and the screen's memory of it (`_stash`), never stepped, never saved (main's
## saves and the Store both refuse while the Arena is open). The fight is the real fight's screen:
## the Stance sheet (its Flee ends the bout: 0.80), the needs bar with HP. 0.67.1 (playtest): what the player
## sees is a "match" (the code keeps "bout"); a match starts at once (the Fight toggle on, both
## sides engaged), framed so both sides show, the map can be dragged about (Centre brings it back);
## "Let it run" and its speeds are gone; each match is written to user://arena/matches.jsonl
## (sim/save/arena_log.gd). When a match is over its card: each person's row opens what they did,
## then Again (a fresh copy), Change setup, Leave (the real world back exactly as it was).

const Arena := preload("res://sim/systems/arena.gd")
const Combat := preload("res://sim/systems/combat.gd")
const Needs := preload("res://sim/systems/needs.gd")
const Explore := preload("res://sim/systems/explore.gd")
const MapView := preload("res://view/map_view.gd")
const Palette := preload("res://view/palette.gd")
const UI := preload("res://view/ui_theme.gd")
const Rows := preload("res://view/rows.gd")
const Pictures := preload("res://view/pictures.gd")
const TileArt := preload("res://view/tile_art.gd")
const FormationPic := preload("res://view/formation_pic.gd")   # 0.67
const ArenaLog := preload("res://sim/save/arena_log.gd")   # 0.67.1: every match, a line of JSON
const Clock := preload("res://sim/core/clock.gd")
const Magic := preload("res://sim/systems/magic.gd")
const PlainNotes := preload("res://view/plain_notes.gd")
const Cards := preload("res://sim/systems/cards.gd")   # 0.75
const StanceCards := preload("res://view/stance_cards.gd")

const LEAST := 0.25
const MOST := 3.0
const STEP := 0.05

## The setup, remembered for the session (not saved): sliders, ground, opponent, who fights.
## `side` holds the real ids.
static var last := {"ground": "field", "foe": "band", "side": [], "tuning": {"attack_speed": 1.0, "charge_speed": 1.0},
		"formation": "",   # 0.67: "" until chosen: the player's own (Loose when none)
		"stances": {},     # 0.68: real id -> {intent, method}, each one's stance for the match (their own until chosen)
		"draws": {}}       # 0.68.1: real id -> [[item, grade], ...] from the armoury (the best-fitting until a tap)

## 0.67.1: where the matches are written (a check points it elsewhere), and the last one's path.
static var log_dir := ArenaLog.DIR
var logged := ""

var m                     # main.gd
var real = null           # the real world while the Arena is open (null otherwise)
var _stash := {}          # main's memory of the real world, and its map view
var bout := 0
var done := false         # the bout under way is over (its card has been shown)
var result := {}          # Arena.summary of the last bout
var _side_seen := false   # `last.side` has been filled from this world's household
var real_changed := false   # 0.75: the player's cards changed on the real world while the Arena was open (saved on leaving)


func _init(p_main) -> void:
	m = p_main


func active() -> bool:
	return real != null


## The world the setup reads its people from: the real one, whichever is on screen.
func real_world():
	return real if real != null else m.world


# --- the setup sheet ------------------------------------------------------------------------------

## 0.69.1 (playtest: "Close on a sub-sheet (a person's sheet in setup, the results) goes to the
## main map instead of back to Arena Setup. Insanity"): one way about. The setup is the Arena's
## root: the button under it is "Leave arena" (`leave`: home as it was; a tap outside the sheet
## does nothing). Every other page of it (a person's stance, the result, a person's match, the
## match's pause) has "Back" there, to the page it came from (`Sheet.back_to`), as has a tap outside it.
const LEAVE := "Leave arena"

func open_setup() -> void:
	var w = real_world()
	var defs = m.defs
	var pc = w.pc_entity()
	m._stop_time()
	var sheet = m.sheet
	sheet.open("Arena · setup")
	sheet.back_to(LEAVE, func(): leave(), false)
	sheet.note("Practice matches. Nothing here is real: no one is hurt, nothing is used up, no time passes at home.", Palette.MUTED)
	if pc == null or not pc.alive:
		sheet.note("There is nobody to fight.", Palette.DANGER)
		sheet.fit()
		return
	var fighters: Array = Arena.fighters(w, defs)
	if not _side_seen or not last.side.has(pc.id):
		last.side = Arena.default_side(w, defs)
		_side_seen = true
	sheet.heading("Your side")
	# 0.67.1 (playtest: "the sheet bounces up and down... Make it a toggle, not a button"): each
	# person's switch flips where it stands: the sheet isn't drawn again, so it keeps its height and
	# its place (the redraw's anchor took the next "In" for the one tapped, "Out" now, and scrolled).
	# 0.68 (playtest: "tapping their name toggles them in and out, which duplicates the actual toggle,
	# so maybe pressing their name lets me change their stance"): the switch is the only way in or out;
	# a tap on the row opens their stance for the match (`open_stance_for`), shown on the row as two
	# pictures (the intent's, the method's) before their gear.
	for e in fighters:
		var on: bool = e == pc or last.side.has(e.id)
		var id: int = e.id
		var you: bool = e == pc
		var b: Button = sheet.compact({"icon": Pictures.figure(w, defs, e), "words": e.name + (" (you)" if you else ""),
				# 0.72 (playtest: "The '+1 armoury' text in the arena setup isn't visible as it goes
				# under the toggle, probably just remove that"): no armoury count on the row (their
				# stance sheet still lists what they draw from it)
				"chips": stance_chips(defs, stance_for(defs, e)) + _gear_chips(w, defs, e),
				"side": {"switch": true, "on": on, "text": "side:%d" % id, "enabled": not you},
				"act": func(): open_stance_for(id),
				"more": "Tap for how they fight this match." + (" You are always in it." if you else "")})
		b.set_meta("stance_of", id)
		var sw: Button = _switch_of(b)
		if sw == null:
			continue
		sw.set_meta("side_of", id)
		if you:
			continue
		sw.toggled.connect(func(now: bool): _set_in(id, now))
	# 0.67: your side's formation (you lead it here); the opponents choose theirs as anyone does
	if String(last.get("formation", "")) == "" or not defs.has("formations", String(last.formation)):
		last.formation = String(pc.ai.get("formation", "loose")) if defs.has("formations", String(pc.ai.get("formation", ""))) else "loose"
	sheet.heading("Your formation")
	sheet.add(FormationPic.grid(defs, String(last.formation), func(id: String):
		last.formation = id
		open_setup()))
	sheet.heading("Opponent")
	for f in Arena.FOES:
		var fid: String = f
		sheet.compact({"icon": _foe_picture(w, defs, f), "words": Arena.label(f), "chips": _chosen_chip(last.foe == f),
				"act": func():
					last.foe = fid
					open_setup(),
				"more": _foe_words(f)})
	sheet.heading("Ground")
	for g in Arena.GROUNDS:
		var gid: String = g
		sheet.compact({"icon": _ground_picture(defs, g), "words": Arena.label(g), "chips": _chosen_chip(last.ground == g),
				"act": func():
					last.ground = gid
					open_setup(),
				"more": _ground_words(g)})
	sheet.heading("Speeds (1.00 is the game as it is)")
	sheet.add(_slider("Attack speed", "attack_speed"))
	sheet.add(_slider("Charge speed", "charge_speed"))
	sheet.action("Start the match", "", true, func(): start())
	sheet.fit()


## 0.68: the stance someone fights this match in: the one chosen for them here (`last.stances`, if
## they can still fight that way), else their own.
static func stance_for(defs, e) -> Dictionary:
	var want: Dictionary = last.get("stances", {}).get(e.id, {})
	var own := {"intent": String(e.stance.get("intent", "defensive")), "method": String(e.stance.get("method", "melee"))}
	if want.is_empty() or not defs.has("intents", String(want.get("intent", ""))) or not Arena.usable(defs, e, String(want.get("method", ""))):
		return own
	return {"intent": String(want.intent), "method": String(want.method)}


## A stance as two pictures: the intent's (FH_stat_intent_<id>) and the method's (melee and ranged
## by their stat pictures, magic by the firebolt's). Each chip's `stat` meta is "intent:<id>" /
## "method:<id>" (what the checks read).
static func stance_chips(defs, st: Dictionary) -> Array:
	var i := String(st.get("intent", "defensive"))
	var mt := String(st.get("method", "melee"))
	var out := [{"icon": Pictures.stat("intent_" + i), "id": "intent_" + i}]
	if mt == "magic":
		out.append({"icon": Pictures.spell(defs, "firebolt"), "id": "method_magic"})
	else:
		out.append({"icon": Pictures.stat(mt), "id": "method_" + mt})
	return out


## 0.68: someone's stance for the match: each intent and each way they can fight (a method they
## have no weapon or bolt for isn't offered), the chosen lit; a tap sets it for this match and the
## next (the real person keeps their own), and Back returns to the setup.
func open_stance_for(id: int) -> void:
	var w = real_world()
	var defs = m.defs
	var e = w.entities.get(id)
	if e == null or not e.alive:
		return
	var sheet = m.sheet
	var cur := stance_for(defs, e)
	var by_card: bool = e == w.pc_entity() and _match_card(e, id) >= 0   # 0.75: a card lit, no intent or method is
	sheet.open("Arena · %s" % e.name)
	sheet.back_to("Back", func(): open_setup())
	sheet.compact({"icon": Pictures.figure(w, defs, e), "words": e.name + (" (you)" if e == w.pc_entity() else ""), "chips": stance_chips(defs, cur)})
	sheet.note("This match only: at home they fight as they always do.", Palette.MUTED)
	if e == w.pc_entity():
		_card_rows(w, defs, e, id)   # 0.75: your stance cards, for this match
	# 0.69.1 (playtest: "tapping a person shows the equipment they'll use. Equipment changes
	# automatically with stance, drawing from the homestead armoury... verify he can SEE the gear"):
	# what they will have in the match, as their copy will (Arena.preview: the stance's weapon taken
	# up, the armoury's pieces drawn and worn), the gear strip any person's sheet shows
	sheet.heading("Gear this match")
	var kit = Arena.preview(defs, e, last.get("stances", {}).get(id, {}), draws_of(w, defs, id), e == w.pc_entity())
	sheet.icon_groups(match_gear(kit))
	sheet.heading("Intent")
	for i in defs.listed("intents"):
		var iid: String = i
		var b: Button = sheet.compact({"icon": Pictures.stat("intent_" + iid), "words": String(defs.get_def("intents", iid).get("label", iid)),
				"chips": _chosen_chip(String(cur.intent) == iid and not by_card),
				"act": func(): _choose_stance(id, iid, String(stance_for(defs, e).method)),
				"more": PlainNotes.of(String(defs.get_def("intents", iid).get("notes", "")))})
		b.set_meta("intent", iid)
	sheet.heading("Method")
	for mm in defs.listed("methods"):
		var mid: String = mm
		if not Arena.usable(defs, e, mid):
			continue
		var b: Button = sheet.compact({"icon": Pictures.spell(defs, "firebolt") if mid == "magic" else Pictures.stat(mid),
				"words": String(defs.get_def("methods", mid).get("label", mid)), "chips": _method_chips(defs, e, mid) + _chosen_chip(String(cur.method) == mid and not by_card),
				"act": func(): _choose_stance(id, String(stance_for(defs, e).intent), mid),
				"more": PlainNotes.of(String(defs.get_def("methods", mid).get("notes", "")))})
		b.set_meta("method", mid)
	# 0.68.1: what they draw from the household's armoury for this match (the best-fitting until a
	# tap: a tap takes a piece up, or puts it back; another of the same use is put back for it)
	var stock: Array = Arena.armoury_stock(w, defs)
	if not stock.is_empty():
		sheet.heading("From the armoury")
		sheet.note("This match only: the armoury keeps its own.", Palette.MUTED)
		var mine: Array = draws_of(w, defs, id)
		for k in stock:
			var item := String(k[0])
			var q := int(k[1])
			if Arena.piece_use(defs, item) == "":
				continue
			var on := mine.any(func(p): return String(p[0]) == item and int(p[1]) == q)
			var b: Button = sheet.compact({"icon": UI.icon(defs, item),
					"words": String(defs.get_def("items", item).label) + ["", " (good)", " (fine)"][clampi(q, 0, 2)],
					"chips": [{"text": "×%d" % int(k[2])}] + _chosen_chip(on),
					"act": func(): toggle_draw(id, item, q)})
			b.set_meta("draw", item)
	if last.get("stances", {}).has(id):
		sheet.action("Their own again", "", true, func():
			last.stances.erase(id)
			open_stance_for(id))
	sheet.fit()


## 0.69.1: the gear strip for a match's copy (main's `_gear_groups`): what is in hand (the weapons,
## a shield or a staff beside them) and what is worn, each with its marks; the rest of a person's
## strip (the tool, the pouch, empty places) is no matter in a fight. What the stance fights with is
## bright and anything else in hand faded (`dim`): a stance changed shows its weapon taken up. A
## Magic stance's bolt is shown by its spell, its blow in the corner.
func match_gear(kit) -> Array:
	var defs = m.defs
	var method := String(kit.stance.get("method", "melee")) if kit.stance is Dictionary else "melee"
	var keep := []
	for g in m._gear_groups(kit, false, true):
		if not (bool(g.get("hand", false)) or String(g.get("word", "")).begins_with("Wears")):
			continue
		var things := []
		for t in g.get("things", []):
			var t2: Dictionary = t.duplicate()
			var d: Dictionary = defs.get_def("items", String(t.get("item", ""))) if t.has("item") else {}
			if d.has("weapon") and not d.has("caster"):
				t2["dim"] = String(d.weapon.get("kind", "melee")) != method
			elif d.has("caster"):
				t2["dim"] = method != "magic"
			t2["used"] = (d.has("weapon") or d.has("caster")) and not bool(t2.get("dim", false))
			things.append(t2)
		var g2: Dictionary = g.duplicate()
		g2["things"] = things
		if things.any(func(x): return bool(x.get("used", false))):
			g2["word"] = "Fights with · " + String(g.get("word", ""))
			g2["colour"] = Palette.HEARTH
		keep.append(g2)
	if method == "magic":
		var bolt: Dictionary = Magic.bolt_weapon(defs, kit)
		if not bolt.is_empty():
			var sp := String(bolt.get("spell", "firebolt"))
			keep.push_front({"word": "Casts", "hand": true, "things": [{"tex": Pictures.spell(defs, sp), "badge": String(bolt.get("damage", "")), "used": true,
					"title": String(defs.get_def("spells", sp).get("label", sp)), "body": "The bolt this match's Magic stance throws first: %s a blow." % String(bolt.get("damage", "")), "abbr": sp.left(5)}]})
	return keep


## 0.68.1: who is on your side, in the order the match takes them (the player first).
func _side_people(w, defs) -> Array:
	var pc = w.pc_entity()
	var out := []
	for e in Arena.fighters(w, defs):
		if e == pc:
			out.push_front(e)
		elif last.side.has(e.id):
			out.append(e)
	return out


## 0.68.1: what `id` draws from the armoury this match: their chosen pieces, else the best-fitting.
func draws_of(w, defs, id: int) -> Array:
	return Arena.draws_for(w, defs, _side_people(w, defs), last.get("stances", {}), last.get("draws", {})).get(id, [])


## 0.68.1: a tap on an armoury piece: taken up (another of the same use put back), or put back.
func toggle_draw(id: int, item: String, q: int) -> void:
	var w = real_world()
	var defs = m.defs
	var mine: Array = draws_of(w, defs, id).duplicate(true)
	var had := mine.filter(func(p): return String(p[0]) == item and int(p[1]) == q)
	if not had.is_empty():
		mine.erase(had[0])
	else:
		var use := Arena.piece_use(defs, item)
		mine = mine.filter(func(p): return Arena.piece_use(defs, String(p[0])) != use)
		mine.append([item, q])
	if not last.has("draws"):
		last["draws"] = {}
	last.draws[id] = mine
	open_stance_for(id)


## 0.75: the player's stance cards on their match sheet: the one this match fights by lit (the one
## chosen here, else the one in use at home), a tap chooses it for the match; and the cards
## themselves, made and changed here on the real world (the next match's copy has them).
func _card_rows(w, defs, e, id: int) -> void:
	var sheet = m.sheet
	var list: Array = Cards.cards(e)
	var cur := _match_card(e, id)
	sheet.heading("Your cards")
	for i in list.size():
		var idx: int = i
		var c: Dictionary = list[i]
		var b: Button = sheet.compact({"words": String(c.get("name", "Card")), "chips": _chosen_chip(cur == idx), "icon": StanceCards.card_picture(c),   # 0.99: not the spade
				"act": func(): _choose_card(id, idx), "more": StanceCards.summary(defs, c)})
		b.set_meta("card", idx)
	var ui = m._cards()
	sheet.nav("Make and change cards", "Kept at home too.", true, func():
		ui.back = func(): open_stance_for(id)
		ui.arena_pick = func(i: int): _choose_card(id, i)
		ui.open_list())


## The card the player fights this match by: the one chosen here, else (nothing chosen here) the
## one in use at home; -1 a preset.
func _match_card(e, id: int) -> int:
	var want: Dictionary = last.get("stances", {}).get(id, {})
	var i := int(want.card) if want.has("card") else (int(e.ai.get("card", -1)) if want.is_empty() else -1)
	return i if i >= 0 and i < Cards.cards(e).size() else -1


func _choose_card(id: int, i: int) -> void:
	var w = real_world()
	var list: Array = Cards.cards(w.entities[id])
	if i < 0 or i >= list.size():
		return
	var d: Dictionary = Cards.derive(list[i])
	if not last.has("stances"):
		last["stances"] = {}
	last.stances[id] = {"card": i, "intent": String(d.intent), "method": String(d.method)}
	open_stance_for(id)


func _choose_stance(id: int, intent: String, method: String) -> void:
	if not last.has("stances"):
		last["stances"] = {}
	last.stances[id] = {"intent": intent, "method": method}
	open_stance_for(id)


## What a method fights with, as a chip: the weapon's blow, or the bolt's.
static func _method_chips(defs, e, method: String) -> Array:
	if method == "magic":
		var bolt: Dictionary = Magic.bolt_weapon(defs, e)
		return [{"text": String(bolt.get("damage", ""))}] if not bolt.is_empty() else []
	var cw: Dictionary = Needs.carried_weapon(defs, e, method)
	return [{"text": String(cw.weapon.damage)}] if not cw.is_empty() and cw.has("weapon") else []


## The switch at the end of a compact row (Sheet.compact puts it beside the row's button).
static func _switch_of(b: Button) -> Button:
	var line := b.get_parent() if b != null else null
	if line == null:
		return null
	for c in line.get_children():
		if c is Button and c != b and c.has_meta("switch"):
			return c
	return null


## In or out of your side, as the switch now stands.
func _set_in(id: int, on: bool) -> void:
	if on and not last.side.has(id):
		last.side.append(id)
	elif not on:
		last.side.erase(id)


func _chosen_chip(on: bool) -> Array:
	return [{"text": "✓ chosen", "tone": "good"}] if on else []


func _gear_chips(w, defs, e) -> Array:
	var out := [{"id": "hp", "text": str(int(e.hp_max))}]
	var mw: Dictionary = Needs.carried_weapon(defs, e, "melee")
	if not mw.is_empty() and mw.has("weapon"):
		out.append({"id": "melee", "text": String(mw.weapon.damage)})
	var rw: Dictionary = Needs.carried_weapon(defs, e, "ranged")
	if not rw.is_empty() and rw.has("weapon"):
		out.append({"id": "ranged", "text": String(rw.weapon.damage)})
	var arm := int(Combat.armour_of(defs, e, w))
	if arm > 0:
		out.append({"id": "armour", "text": str(arm)})
	return out


func _foe_picture(w, defs, f: String) -> Texture2D:
	match f:
		"band":
			return Pictures.of(defs, "item:club")
		"wolves":
			return Pictures.of(defs, "animal:wolf")
		"boar":
			return Pictures.of(defs, "animal:boar")
		"dead":
			return Pictures.of(defs, "spell:raise_thrall")
		"caster":
			return Pictures.of(defs, "spell:firebolt")
		"mirror":
			return Pictures.figure(w, defs, w.pc_entity())
	return null


func _ground_picture(defs, g: String) -> Texture2D:
	match g:
		"field":
			return TileArt.terrain_picture(defs, "meadow") if defs.has("terrain", "meadow") else null
		"palisade":
			return Pictures.of(defs, "structure:palisade")
		"woods":
			return TileArt.terrain_picture(defs, "forest") if defs.has("terrain", "forest") else null
		"home":
			return Pictures.of(defs, "structure:hut")
		"bridge":
			return Pictures.of(defs, "structure:timber_bridge")
	return null


static func _foe_words(f: String) -> String:
	return {"band": "Matched to your side: more of them, better armed, more skilled", "wolves": "Hungry, as many and as fierce as your side calls for",
			"boar": "A sounder of boars, as many as your side calls for", "dead": "Masterless, after the living, matched to your side",
			"caster": "A band with a hedge mage, matched to your side", "mirror": "Your side against itself"}.get(f, "")


static func _ground_words(g: String) -> String:
	return {"field": "Open grass", "palisade": "A wall in front of you, a gap in it", "woods": "Trees between you",
			"home": "The land round your home, as it stands", "bridge": "A narrow crossing"}.get(g, "")


## A slider for one of Combat.tune's knobs: its name, the multiplier as it stands (x1.25), − and
## + by 0.05, the slider from 0.25 to 3 with 1.00 marked under it, and "1×" to put it back.
func _slider(title: String, key: String) -> Control:
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 2)
	box.set_meta("slider", key)
	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 6)
	var name_l := UI.label(title, 15, Palette.TEXT)
	name_l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	name_l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	top.add_child(name_l)
	var value := UI.label("", 18, Palette.HEARTH)
	value.add_theme_font_override("font", UI.font(700))
	value.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	value.custom_minimum_size.x = 64
	value.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	value.set_meta("value_of", key)
	top.add_child(value)
	var s := HSlider.new()
	s.min_value = LEAST
	s.max_value = MOST
	s.step = STEP
	s.custom_minimum_size = Vector2(0, 36)
	s.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	s.mouse_filter = Control.MOUSE_FILTER_STOP
	s.set_meta("slider_of", key)
	var shown := func(v: float):
		value.text = "×%.2f" % v
		value.add_theme_color_override("font_color", Palette.HEARTH if absf(v - 1.0) > 0.001 else Palette.TEXT)
	var set_v := func(v: float):
		var c := clampf(snappedf(v, STEP), LEAST, MOST)
		last.tuning[key] = c
		if absf(s.value - c) > 0.0001:
			s.set_value_no_signal(c)
		shown.call(c)
		if active() and not done:
			Arena.set_tuning(m.world, last.tuning)
	for spec in [["−", -STEP], ["+", STEP]]:
		var d: float = spec[1]
		var b := UI.button(spec[0], func(): set_v.call(float(last.tuning.get(key, 1.0)) + d), 44)
		b.custom_minimum_size.y = 40
		top.add_child(b)
	var one := UI.button("1×", func(): set_v.call(1.0), 52)
	one.custom_minimum_size.y = 40
	top.add_child(one)
	box.add_child(top)
	s.value = float(last.tuning.get(key, 1.0))
	shown.call(s.value)
	s.value_changed.connect(func(v: float): set_v.call(v))
	box.add_child(s)
	var mark := Mark.new()
	mark.at = (1.0 - LEAST) / (MOST - LEAST)
	mark.custom_minimum_size = Vector2(0, 14)
	box.add_child(mark)
	return box


## The marks under a slider: its ends and 1.00 (the game as it is).
class Mark extends Control:
	var at := 0.0
	func _draw() -> void:
		var f := UI.font(600)
		var grab := 10.0   # (the slider's grabber: its ends sit this far in)
		var x := grab + (size.x - 2.0 * grab) * at
		draw_line(Vector2(x, 0), Vector2(x, 5), Palette.HEARTH, 2.0)
		draw_string(f, Vector2(x - 12, 14), "1.00", HORIZONTAL_ALIGNMENT_LEFT, -1, UI.px(10), Palette.HEARTH)
		draw_string(f, Vector2(0, 14), "0.25", HORIZONTAL_ALIGNMENT_LEFT, -1, UI.px(10), Palette.MUTED)
		draw_string(f, Vector2(size.x - 24, 14), "3.00", HORIZONTAL_ALIGNMENT_LEFT, -1, UI.px(10), Palette.MUTED)


# --- matches -------------------------------------------------------------------------------------

## A fresh match from the setup: built from the real world, swapped in, and begun at once (0.67.1,
## playtest: "sometimes the fight starts immediately, and sometimes I have to push the fight
## toggle"): the Fight toggle on, both sides already engaged (Arena.build), the view framed on both.
func start() -> void:
	var w = real_world()
	var pc = w.pc_entity()
	if pc == null or not pc.alive:
		return
	if active() and not done and String(m.world.arena.get("ended", "")) == "":
		m._finish_step()
		m.world.arena["ended"] = "left"   # (a match given up for a new one is written as left)
		_write_log()
	m.sheet.close()
	m._finish_step()
	m._stop_time()
	bout += 1
	var setup := {"ground": last.ground, "foe": last.foe, "side": last.side.duplicate(), "tuning": last.tuning.duplicate(), "bout": bout,
			"formation": String(last.get("formation", "")), "stances": last.get("stances", {}).duplicate(true),
			"draws": last.get("draws", {}).duplicate(true)}
	var a = Arena.build(w, m.defs, setup)
	_swap_in(a)
	done = false
	result = {}
	logged = ""
	m.hud.toast("%s · %s. Nothing here is real." % [Arena.label(String(last.foe)), Arena.label(String(last.ground))], Palette.TEXT, 3.0)
	m.map_view.frame_fight(_fighters_on_map(a), true)
	_run_on()


## Everyone of either side still about: what the view frames.
static func _fighters_on_map(a) -> Array:
	var out := []
	for which in ["you", "foe"]:
		for id in a.arena.get("sides", {}).get(which, []):
			var e = a.entities.get(int(id))
			if e != null and e.alive and e.pos != null:
				out.append(e)
	return out


## Once a frame from main while the Arena is open: the framing, and the match's end. With the
## player fallen the match goes on by itself (time runs while no sheet or menu is up).
func frame() -> void:
	if not active() or done:
		return
	var w = m.world
	var pc = w.pc_entity()
	if Engine.get_process_frames() % 10 == 0:
		m.map_view.frame_fight(_fighters_on_map(w))
	_place_centre()
	if not pc.alive and not m.sheet.visible and not m.menu.visible and not m.holding:
		_run_on()
	var why := Arena.over(w, m.defs)
	if why != "":
		finish()


## 0.67.1: Centre, over the map's top right while the view is dragged off the fight.
var centre_button: Button = null

func _centre_button() -> void:
	if centre_button == null or not is_instance_valid(centre_button):
		centre_button = UI.button("Centre", func():
			if active():
				m.map_view.centre(), 96)
		centre_button.name = "ArenaCentre"
		m.hud.add_child(centre_button)
	centre_button.hide()


func _place_centre() -> void:
	if centre_button == null or not is_instance_valid(centre_button):
		return
	var show: bool = active() and m.map_view.panned and not m.sheet.visible
	centre_button.visible = show
	if show:
		var top: float = m.hud.top_panel.get_global_rect().end.y if m.hud.top_panel != null and m.hud.top_panel.is_visible_in_tree() else 40.0
		centre_button.position = Vector2(m.hud.size.x - centre_button.size.x - 12.0, top + 12.0)


func _run_on() -> void:
	if not m.holding:
		m.holding = true
		m._acc = 0.0
	m.hud.hold_button.set_pressed_no_signal(true)


## The player ran: Flee ends the match.
func flee() -> void:
	if not active() or done:
		return
	m._finish_step()
	m.world.arena["ended"] = "fled"
	finish()


func finish() -> void:
	m._finish_step()
	m._stop_time()
	m.hud.hold_button.set_pressed_no_signal(false)
	done = true
	result = Arena.summary(m.world, m.defs)
	_write_log()
	# the match's world is done with: everyone out of the fight, so the screen leaves the fight's
	# (the top bar back) before the card is laid out under it
	for id in m.world.entity_ids():
		Combat.leave_combat(m.world, m.world.entities[id])
	m._refresh_hud()
	await m.get_tree().process_frame
	if active() and done:
		open_results()


## 0.67.1 (playtest: "definitely log everything that happens in the arena, that's a gold mine for
## balance"): the match, whole, a line of user://arena/matches.jsonl (ArenaLog; nothing else is
## written), and a line in the phone's log (`adb logcat -s godot:*`).
func _write_log() -> void:
	var w = m.world
	if w == null or w.arena.is_empty() or logged != "":
		return
	var r = real_world()
	var extra := {"utc": Time.get_datetime_string_from_system(true), "version": String(ProjectSettings.get_setting("application/config/version", "")),
			"real_day": Clock.day(int(r.time)) if r != null else -1, "real_seed": int(r.world_seed) if r != null else 0,
			"side_real": last.side.duplicate(), "formation": String(last.get("formation", ""))}
	var rec: Dictionary = Arena.record(w, m.defs, extra)
	logged = ArenaLog.append(rec, log_dir)
	var o: Dictionary = rec.outcome
	var who: String = {"you": "your side won", "foe": "they won"}.get(String(o.winner), "no winner")
	print("ARENA match %d: %s v %s, %s in %d:%02d (%s), file %s" % [bout, String(rec.ground), String(rec.foe), who, int(o.seconds) / 60, int(o.seconds) % 60,
			String(o.why), ProjectSettings.globalize_path(logged) if logged != "" else "(not written)"])


func open_results() -> void:
	var w = m.world
	var defs = m.defs
	var s := result
	var sheet = m.sheet
	sheet.open("Match %d · the result" % bout)   # (its own name: a fresh card starts at its top)
	sheet.back_to("Back", func(): open_setup())   # 0.69.1: to the setup, the Arena's root
	var head: String = {"you": "Your side won", "foe": "They won"}.get(String(s.get("winner", "")), "No winner")
	var why: String = {"won": "nobody of theirs left standing", "lost": "nobody of yours left standing", "fled": "you fled",
			"they_yielded": "they gave up", "yielded": "your side gave up",
			"time": "time ran out", "quiet": "the fighting stopped", "left": "left"}.get(String(s.get("why", "")), "")
	var hl := UI.label(head, 22, Palette.GOOD if s.get("winner", "") == "you" else (Palette.DANGER if s.get("winner", "") == "foe" else Palette.TEXT))
	hl.add_theme_font_override("font", UI.font(700))
	hl.set_meta("winner", String(s.get("winner", "")))
	sheet.add(hl)
	sheet.chip_line([{"id": "time", "text": "%d rounds" % int(s.get("rounds", 0))}, {"text": "%d min" % int(s.get("minutes", 0))}, {"text": why}])
	for which in ["you", "foe"]:
		sheet.heading("Your side" if which == "you" else "Their side")
		for p in s.get("people", []):
			if p.side != which:
				continue
			var e = w.entities.get(int(p.id))
			var pid := int(p.id)
			var b: Button = sheet.compact({"icon": Pictures.figure(w, defs, e) if e != null else null, "words": String(p.name) + (" (you)" if p.pc else ""),
					"chips": result_chips(defs, p), "act": func(): open_person(pid)})
			b.set_meta("result_of", pid)
	sheet.action("Again", "", true, func(): start())
	sheet.fit()


## A person's row on the card: icons and numbers only (playtest: "probably remove the dealt/taken
## text to make room, so just <damageicon>43 <healthicon>9"): damage dealt, damage taken, healing
## given, blows their wards turned (each only when there was any), and whether they fell or broke.
static func result_chips(defs, p: Dictionary) -> Array:
	var chips := [{"id": "damage", "text": str(int(p.dealt))}, {"id": "hurt", "text": str(int(p.taken)), "tone": "bad" if int(p.taken) > 0 else ""}]
	if int(p.get("healed", 0)) > 0:
		chips.append({"id": "heal", "text": str(int(p.healed)), "tone": "good"})
	if int(p.get("warded", 0)) > 0:
		chips.append({"icon": Pictures.spell(defs, "ward"), "text": str(int(p.warded)), "tone": "good", "id": "ward"})
	if p.fell:
		chips.append({"text": "fell", "tone": "bad"})
	elif p.broke or p.get("fled", false):
		chips.append({"text": "ran", "tone": "bad"})
	return chips


## 0.68: the person sheet's healing and warding: [{title, chips}] for "Gave" and "Received", each
## only when there was any (the heal picture and HP mended; the ward's and the damage it stopped).
static func heal_lines(defs, p: Dictionary) -> Array:
	var out := []
	for side in [["Gave", "healed", "warded"], ["Received", "heal_got", "ward_got"]]:
		var chips := []
		if int(p.get(side[1], 0)) > 0:
			chips.append({"id": "heal", "text": str(int(p[side[1]])), "tone": "good"})
		if int(p.get(side[2], 0)) > 0:
			chips.append({"icon": Pictures.spell(defs, "ward"), "text": str(int(p[side[2]])), "tone": "good", "id": "ward"})
		if not chips.is_empty():
			out.append({"title": side[0], "chips": chips})
	return out


## What one person did in the match (0.67.1, playtest: "Clicking the button should show what that
## person did"): blows struck and landed, damage dealt and taken, kills, who they fought, spells
## cast, healing and warding given, and how it ended for them.
func open_person(id: int) -> void:
	var p := {}
	for x in result.get("people", []):
		if int(x.id) == id:
			p = x
	if p.is_empty():
		return
	var w = m.world
	var defs = m.defs
	var e = w.entities.get(id)
	var sheet = m.sheet
	sheet.open("Match %d · %s" % [bout, String(p.name)])
	sheet.back_to("Back", func(): open_results())
	var top: Button = sheet.compact({"icon": Pictures.figure(w, defs, e) if e != null else null, "words": String(p.name) + (" (you)" if p.pc else ""),
			"chips": result_chips(defs, p)})
	top.set_meta("person_of", id)
	var end_words := "Fell" if p.fell else ("Broke and ran" if p.broke else ("Ran" if p.fled else "Still standing"))
	sheet.chip_line([{"id": "hp", "text": "%d/%d" % [int(p.hp), int(p.hp_max)]}, {"text": "STR %d" % int(p.strength)},
			{"text": end_words, "tone": "bad" if p.fell or p.broke or p.fled else "good"}])
	sheet.heading("Blows")
	var lines := []
	lines.append("%d struck, %d landed%s" % [int(p.blows), int(p.landed), (", %d into Strength" % int(p.crits)) if int(p.crits) > 0 else ""])
	lines.append("%d damage dealt, %d taken" % [int(p.dealt), int(p.taken)])
	if int(p.kills) > 0:
		lines.append("%d brought down" % int(p.kills))
	for l in lines:
		sheet.note(l, Palette.TEXT)
	if not p.get("fought", {}).is_empty():
		sheet.heading("Fought")
		var fs := []
		for nm in p.fought:
			fs.append({"text": "%s ×%d" % [nm, int(p.fought[nm])]})
		sheet.chip_line(fs)
	if not p.get("casts", {}).is_empty():
		sheet.heading("Magic")
		var cs := []
		for sp in p.casts:
			cs.append({"icon": Pictures.spell(defs, String(sp)), "text": "×%d" % int(p.casts[sp])})
		sheet.chip_line(cs)
	# 0.68 (playtest: "Post-match individual summaries need to include how much damage was healed or
	# warded"): healing and warding, given and received, as icons and numbers like the rows (HP
	# mended back; damage a ward actually stopped), each line only when there was any
	for spec in heal_lines(defs, p):
		sheet.heading(String(spec.title))
		sheet.chip_line(spec.chips)
	# 0.68.1 (the designer: "a line-by-line breakdown of everything they did, in order"): folded
	# under one row, the match's time by each line
	var said: Array = Arena.lines_for(w, defs, id)
	if not said.is_empty():
		sheet.begin_fold("Blow by blow (%d)" % said.size(), "arena:lines", true)
		for l in said:
			sheet.note("%s  %s" % [String(l[0]), String(l[1])], Palette.TEXT)
		sheet.end_fold()
	sheet.fit()


## Menu while the Arena is open: back to it, end the match, change the setup, leave.
func open_pause() -> void:
	if done:
		open_results()
		return
	m._stop_time()
	var sheet = m.sheet
	sheet.open("Match %d" % bout)
	sheet.half()   # 1.5 (sheet_two_sizes)
	sheet.back_to("Back", func():   # 0.69.1: back to the fight
		sheet.close()
		_run_on())
	sheet.note("%s · %s. Nothing here is real." % [Arena.label(String(m.world.arena.get("foe", ""))), Arena.label(String(m.world.arena.get("ground", "")))], Palette.MUTED)
	sheet.heading("Speeds")
	sheet.add(_slider("Attack speed", "attack_speed"))
	sheet.add(_slider("Charge speed", "charge_speed"))
	sheet.action("End the match", "", true, func():
		m.world.arena["ended"] = "time"
		finish())
	sheet.action("Change setup", "", true, func(): open_setup())
	sheet.fit()


## Back to the real world, exactly as it was put aside. A match left unfinished is logged as left.
func leave() -> void:
	if not active():
		m.sheet.close()
		return
	if not done and String(m.world.arena.get("ended", "")) == "":
		m._finish_step()
		m.world.arena["ended"] = "left"
		_write_log()
	m.sheet.close()
	m._finish_step()
	m._stop_time()
	m._drop_run()
	var arena_view = m.map_view
	var w = real
	m.world = w
	m.map_view = _stash.map_view
	m.map_view.process_mode = Node.PROCESS_MODE_INHERIT
	m.map_view.show()
	if m.map_view._camera != null:
		m.map_view._camera.make_current()
	if is_instance_valid(arena_view) and arena_view != m.map_view:
		arena_view.queue_free()
	for k in _stash.vars:
		m.set(k, _stash.vars[k])
	if real_changed:   # 0.75: cards made or changed in the Arena are the real world's: saved now
		real_changed = false
		m.call_deferred("_save_async")
	m.minimap.set_world(w)
	Explore._memo = {}
	real = null
	_stash = {}
	done = false
	if is_instance_valid(centre_button):
		centre_button.hide()
	m.dirty = false
	m.hud.hold_button.set_pressed_no_signal(false)
	m._refresh_menu()
	m._refresh_hud()
	m.map_view.centre()


## The screen's memory of a world (main's vars): put aside with the real world, given back on leave.
const KEEP := ["_seen_events", "_purged_seen", "_skills_of", "_skills_seen", "_xp_said_at", "_season_seen", "_season_due",
		"_sky_seen", "_sight_cache", "_sight_marked", "_sight_marked_at", "_last_morning", "_kept_seen", "_trend_hist", "_trend_pc",
		"_fight_seen_at", "_fight_toast_owed", "_my_things", "_last_step_pos", "_got_away_at", "_reach", "_reach_key",
		"_sleep_memo", "_drink_memo", "_eat_memo", "_pack_seen", "_since_save", "_do_last"]


func _swap_in(a) -> void:
	m._finish_step()
	m._hold_world()
	m._drop_run()
	var old_view = m.map_view
	if real == null:
		# the real world goes aside whole: saved first (what it was a moment ago is on disk), its
		# map view kept (hidden, not processing), the screen's memory of it with it
		real = m.world
		if m.dirty:
			m._save_now()
		m.store.flush()
		var vars := {}
		for k in KEEP:
			var v = m.get(k)
			vars[k] = v.duplicate(true) if (v is Array or v is Dictionary) else v
		_stash = {"map_view": old_view, "vars": vars}
		old_view.hide()
		old_view.process_mode = Node.PROCESS_MODE_DISABLED
	elif is_instance_valid(old_view) and old_view != _stash.map_view:
		old_view.queue_free()
	m.world = a
	var mv := MapView.new()
	m.add_child(mv)
	m.move_child(mv, 0)
	mv.fight_view = true   # 0.67.1: framed on the fight, and it can be dragged about
	mv.framing = true
	mv.setup(a, m.defs)
	mv.tapped.connect(m._on_map_tapped)
	mv.inspected.connect(m._open_inspect)
	m.map_view = mv
	if mv._camera != null:
		mv._camera.make_current()   # (the real map view's camera, put aside, was the viewport's)
	m.minimap.set_world(a)
	Explore._memo = {}
	m._seen_events = a.events.size()
	m._purged_seen = 0
	m._skills_of = -1
	m._season_seen = ""
	m._season_due = ""
	m._sky_seen = ""
	m._sight_cache = []
	m._sight_marked = {}
	m._last_morning = ""
	m._kept_seen = {}
	m._trend_hist = {}
	m._trend_pc = -1
	m._fight_seen_at = -1
	m._my_things = {}
	m._last_step_pos = null
	m._reach_key = ""
	m.dirty = false
	m.hud._death.hide()
	m.hud.hold_button.disabled = false
	m._refresh_hud()
	mv.centre()
	_centre_button()
