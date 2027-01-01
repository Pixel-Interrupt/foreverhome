extends RefCounted
## 0.68 (playtest: "the Pack's Equipped section shows every slot, including empty ones, as a greyed
## outline with the slot's picture, so the player sees what they could improve"): the slots a
## person has, read from the data, what goes in each, and an empty one's picture and card. View
## only; nothing saved.
##
## The slots: the hands (`melee`, `ranged`: items with a `weapon` of that kind), the other hand
## (`shield`: items with `block`), every place clothing is worn (the items' `slot`, in WEAR_ORDER
## first, then any other the data names), the tool slot (Tools.takes_slot), the coin pouch
## (items with `pouch`: systems/pouch.gd), the belt, and transport (a cart or pack: `carry_mult`).

const UI := preload("res://view/ui_theme.gd")
const Palette := preload("res://view/palette.gd")
const Tools := preload("res://sim/systems/tools.gd")
const Pouch := preload("res://sim/systems/pouch.gd")
const Belt := preload("res://sim/systems/belt.gd")   # 0.92: the potion belt

const WEAR_ORDER := ["body", "cloak", "head", "feet", "hands"]
## The words a slot is called by on its row ("in hand", "shoulders"...).
const ROLE := {"melee": "in hand", "ranged": "to shoot", "shield": "shield", "body": "body", "cloak": "shoulders",
		"head": "head", "feet": "feet", "hands": "hands", "tool": "tool", "pouch": "pouch", "belt": "belt", "transport": "transport"}
## What goes there, in a word or two (the card's first line).
const WHAT := {"melee": "a weapon for close up", "ranged": "something to throw or shoot", "shield": "a shield, in the hand a one-handed weapon leaves free",
		"body": "clothes for the body", "cloak": "a cloak or cape over the shoulders", "head": "a cap", "feet": "boots",
		"hands": "gloves or mittens", "tool": "a tool, held for the work it speeds", "pouch": "a coin pouch: coin in it is never put away",
		"belt": "a potion belt: draughts on it are drunk in a fight without losing the round",
		"transport": "a handcart, a sumpter pack, or a pikau pack: you carry far more, and a full load slows you"}
## The picture an empty slot is drawn with (an outline of it), when the data has the item.
const PICTURE := {"melee": "spear", "ranged": "sling", "shield": "shield", "body": "peasant_clothes", "cloak": "wool_cloak",
		"head": "iron_cap", "feet": "felt_boots", "hands": "wool_mittens", "tool": "stone_axe", "pouch": "hide_purse", "belt": "hide_belt", "transport": "handcart"}
## 1.3 (transport_slot; the designer: "Let's add a... Transport? Equipment slot where handcarts and
## Sumpter packs go so they don't hang around in the pack"): the load-carrier that counts
## (Inventory.carrier: the best `carry_mult` carried) shows here, not under Carried. Carried is how it
## is used, so it has no Unequip: its row puts it down (Drop, or Store at a store).
const TRANSPORT := "transport"
const SHOW_MOST := 6   # what goes in a slot, on its card: at most this many, the rest counted

static var _outlines := {}


## Every slot, in the screen's order: ["melee", "ranged", "shield", "body", ..., "tool", "pouch"].
static func slots(defs) -> Array:
	var out := ["melee", "ranged", "shield"]
	var wear := []
	for id in defs.ids("items"):
		var d: Dictionary = defs.get_def("items", id)
		var s := String(d.get("slot", ""))
		if s != "" and "clothing" in d.get("tags", []) and not s in wear:
			wear.append(s)
	for s in WEAR_ORDER:
		if s in wear:
			out.append(s)
	var rest := wear.filter(func(s): return not s in WEAR_ORDER)
	rest.sort()
	out.append_array(rest)
	out.append("tool")
	if not Pouch.pouches(defs).is_empty():
		out.append("pouch")
	if not Belt.belts(defs).is_empty():
		out.append("belt")
	if not goes_in(defs, TRANSPORT).is_empty():   # 1.3 (transport_slot): the load-carrier in use
		out.append(TRANSPORT)
	return out


## The items that go in `slot`, in the data's order.
static func goes_in(defs, slot: String) -> Array:
	var out := []
	var ids: Array = defs.ids("items").duplicate()
	ids.sort()
	for id in ids:
		var d: Dictionary = defs.get_def("items", id)
		var ok := false
		match slot:
			"melee", "ranged":
				ok = d.has("weapon") and String(d.weapon.get("kind", "")) == slot and not d.has("caster")
			"shield":
				ok = int(d.get("block", 0)) > 0
			"tool":
				ok = Tools.takes_slot(defs, String(id)) and not d.has("weapon")
			"pouch":
				ok = Pouch.is_pouch(defs, String(id))
			"belt":
				ok = Belt.is_belt(defs, String(id))
			"transport":
				ok = float(d.get("carry_mult", 1.0)) > 1.0
			_:
				ok = String(d.get("slot", "")) == slot and "clothing" in d.get("tags", [])
		if ok:
			out.append(String(id))
	return out


static func role(slot: String) -> String:
	return String(ROLE.get(slot, slot))


## The slot's picture: the outline of PICTURE's item (else the first thing that goes there).
static func picture(defs, slot: String) -> Texture2D:
	var item := String(PICTURE.get(slot, ""))
	if item == "" or not defs.has("items", item):
		var all := goes_in(defs, slot)
		item = String(all[0]) if not all.is_empty() else ""
	if item == "":
		return null
	return outline(UI.icon(defs, item))


## A picture's outline, greyed: its edge pixels in faded ink, a faint wash inside. Kept.
static func outline(tex: Texture2D) -> Texture2D:
	if tex == null:
		return null
	var key := tex.get_instance_id()
	if _outlines.has(key):
		return _outlines[key]
	var src := tex.get_image()
	if src == null:
		return null
	if src.is_compressed():
		src.decompress()
	src.convert(Image.FORMAT_RGBA8)
	var w := src.get_width()
	var h := src.get_height()
	var out := Image.create(w, h, false, Image.FORMAT_RGBA8)
	var ink := Color(Palette.MUTED, 0.9)
	var wash := Color(Palette.MUTED, 0.14)
	for y in h:
		for x in w:
			if src.get_pixel(x, y).a < 0.5:
				continue
			var edge := false
			for dv in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
				var p: Vector2i = Vector2i(x, y) + dv
				if p.x < 0 or p.y < 0 or p.x >= w or p.y >= h or src.get_pixel(p.x, p.y).a < 0.5:
					edge = true
					break
			out.set_pixel(x, y, ink if edge else wash)
	var t := ImageTexture.create_from_image(out)
	_outlines[key] = t
	return t


## An empty slot's card: what goes there, and how each is come by ("made where, from what"):
## `recipe` (a process's definition -> its line: what goes in, where, how long, the skill).
static func card(defs, slot: String, recipe: Callable) -> String:
	var lines := PackedStringArray()
	lines.append("Empty. Goes here: %s." % String(WHAT.get(slot, "something to wear")))
	var all := goes_in(defs, slot)
	var shown := 0
	for item in all:
		if shown >= SHOW_MOST:
			break
		var d: Dictionary = defs.get_def("items", item)
		var how := PackedStringArray()
		for pid in defs.ids("processes"):
			var p: Dictionary = defs.get_def("processes", pid)
			if p.get("outputs", []).any(func(o): return String(o.item) == item):
				how.append(String(recipe.call(p)))
				break
		var more := ""
		if slot == "pouch":
			more = " (holds %d coin)" % Pouch.size_of(defs, item)
		elif slot == "belt":
			more = " (holds %d potion%s)" % [Belt.size_of(defs, item), "" if Belt.size_of(defs, item) == 1 else "s"]
		lines.append("%s%s: %s" % [String(d.get("label", item)), more, how[0] if not how.is_empty() else "found, traded, or bought"])
		shown += 1
	if all.size() > shown:
		lines.append("and %d more." % (all.size() - shown))
	return "\n".join(lines)
