extends SceneTree
## 0.73: pictures of people in their gear, for looking at by eye (view/gear_art.gd, view/dress.gd).
## Each scenario is drawn twice, as the map drew it before (the bare figure) and as it does now
## (dressed), magnified, side by side on a patch of grass; one PNG a scenario and a contact sheet
## of them all. Headless: images only, no viewport.
##   godot --headless --path game --script res://tools/shots073.gd -- --out /abs/dir [--scale 8]

const Defs := preload("res://sim/defs/defs.gd")
const World := preload("res://sim/state/world.gd")
const Inventory := preload("res://sim/systems/inventory.gd")
const Clock := preload("res://sim/core/clock.gd")
const Pictures := preload("res://view/pictures.gd")
const Dress := preload("res://view/dress.gd")
const GearArt := preload("res://view/gear_art.gd")
const Args := preload("res://tools/args.gd")

const GRASS := Color("5a7a3a")
const GRASS_DARK := Color("4e6c33")
const NIGHT := Color("1c2230")

## [name, who ("pc" or a villager's index), stance method, items, enchant {item: spell}, doing (""
## standing, "sleep", or a process worked at), night]
const SCENES := [
	["bare", "pc", "melee", [], {}, "", false],
	["staff_mage", "pc", "magic", ["staff_firebolt", "wool_cloak", "felt_boots"], {}, "", false],
	["spear_and_shield", 0, "melee", ["iron_spear", "shield", "iron_cap", "quilted_jerkin"], {}, "", false],
	["tower_and_club", 1, "melee", ["club", "tower_shield", "leather_jerkin", "hide_cloak"], {}, "", false],
	["pike", 2, "melee", ["pike", "iron_cap", "quilted_jerkin"], {}, "", false],
	["greatsword", 3, "melee", ["greatsword", "lined_cloak", "wool_mittens"], {}, "", false],
	["maul", 4, "melee", ["maul", "leather_jerkin", "felt_boots"], {}, "", false],
	["axe", 0, "melee", ["axe", "reed_cape"], {}, "", false],
	["knife", 1, "melee", ["knife", "wool_cape", "hide_purse"], {}, "", false],
	["bow", 2, "ranged", ["bow", "hide_cloak"], {}, "", false],
	["longbow", 3, "ranged", ["longbow", "iron_cap", "leather_jerkin"], {}, "", false],
	["sling_and_shield", 4, "ranged", ["sling", "shield", "wool_cloak"], {}, "", false],
	["idol_and_shield", "pc", "magic", ["idol_firebolt", "shield", "lined_cloak"], {}, "", false],
	["spear_wooden", 0, "melee", ["spear", "peasant_clothes"], {}, "", false],
	["flame_edge_axe", 1, "melee", ["axe", "quilted_jerkin"], {"axe": "flame_edge"}, "", false],
	["warded_shield", 2, "melee", ["iron_spear", "shield", "iron_cap"], {"shield": "warding"}, "", false],
	["warm_cloak", 3, "melee", ["club", "wool_cloak"], {"wool_cloak": "warmth_weave"}, "", false],
	["warded_shield_night", 2, "melee", ["iron_spear", "shield", "iron_cap"], {"shield": "warding"}, "", true],
	["asleep", 0, "melee", ["iron_spear", "shield", "iron_cap", "quilted_jerkin"], {}, "sleep", false],
	["at_work_quarry", 1, "melee", ["iron_spear", "shield", "pickaxe", "leather_jerkin"], {}, "quarry_stone", false],
	["at_work_harvest", 4, "melee", ["club", "sickle", "reed_cape"], {}, "harvest", false],
	["unknown_item", 1, "melee", ["test_halberd", "test_hood"], {}, "", false],
]

var defs
var w
var scale := 8


func _initialize() -> void:
	var args := Args.parse()
	var out := String(args.get("out", ""))
	scale = int(args.get("scale", "8"))
	if out == "":
		print("--out /abs/dir is needed")
		quit(1)
		return
	DirAccess.make_dir_recursive_absolute(out)
	defs = Defs.new()
	if not defs.load_dir("res://data"):
		print("data errors")
		quit(1)
		return
	# Two items the data doesn't have, to show the fallbacks (a weapon and a cap with no look).
	defs.by_kind["items"]["test_halberd"] = {"id": "test_halberd", "label": "halberd", "weight": 3.0, "tags": ["tool"], "weapon": {"kind": "melee", "damage": "d10", "range": 2, "hands": 2}}
	defs.by_kind["items"]["test_hood"] = {"id": "test_hood", "label": "hood", "weight": 0.5, "tags": ["clothing"], "slot": "head", "properties": {"insulation": 1}}
	defs._sorted.erase("items")   # (the sorted ids were listed before these two)
	w = World.new()
	w.found(defs, 7, "2026-01-01T00:00:00Z")
	w._defs = defs
	var folk := []
	for id in w.entity_ids():
		var e = w.entities[id]
		if e.kind == "person" and id != w.pc and e.alive:
			folk.append(e)
	var tiles := []
	for sc in SCENES:
		var e = w.pc_entity() if sc[1] is String else folk[int(sc[1]) % folk.size()]
		var keep_inv: Array = e.inventory.duplicate(true)
		var keep_stance = e.stance.duplicate(true) if e.stance is Dictionary else e.stance
		var keep_action = e.action
		var keep_ai: Dictionary = e.ai.duplicate(true)
		e.inventory.clear()
		for it in sc[3]:
			Inventory.add(e.inventory, String(it), 1)
		for it in sc[4]:
			for s in e.inventory:
				if String(s.item) == String(it):
					s["en"] = {"id": String(sc[4][it]), "until": int(w.time) + 10 * Clock.DAY, "by": e.id}
		e.ai.erase("hand")
		e.ai.erase("wear")
		e.ai.erase("tool")
		e.stance = {"intent": "defensive", "method": String(sc[2])}
		var doing := String(sc[5])
		e.action = null if doing == "" else ({"type": "sleep"} if doing == "sleep" else {"type": "work", "process": doing, "progress": 0, "repeat": false, "done": 0})
		var keep_spells: Array = e.spells.duplicate()
		if String(sc[2]) == "magic":
			for sp in ["firebolt", "mend"]:
				if not sp in e.spells:
					e.spells.append(sp)
		var before: Texture2D = Pictures.figure(w, defs, e)
		var dress: Dictionary = Dress.of(w, defs, e)
		var after: Texture2D = Pictures.dressed(w, defs, e, dress)
		var img := _pair(before.get_image(), after.get_image(), bool(sc[6]))
		img.save_png(out.path_join("%02d_%s.png" % [tiles.size(), sc[0]]))
		print("%s: %s" % [sc[0], dress.key])
		tiles.append(img)
		e.inventory.clear()
		e.inventory.append_array(keep_inv)
		e.stance = keep_stance
		e.action = keep_action
		e.ai = keep_ai
		e.spells = keep_spells
	var per := 5
	var tw: int = tiles[0].get_width()
	var th: int = tiles[0].get_height()
	var sheet := Image.create(tw * per, th * ((tiles.size() + per - 1) / per), false, Image.FORMAT_RGBA8)
	sheet.fill(Color("20201c"))
	for i in tiles.size():
		sheet.blit_rect(tiles[i], Rect2i(Vector2i.ZERO, Vector2i(tw, th)), Vector2i((i % per) * tw, (i / per) * th))
	sheet.save_png(out.path_join("contact_sheet.png"))
	print("made %d dressed figures; %d pictures in %s" % [GearArt.made, tiles.size() + 1, out])
	quit(0)


## Before and after, magnified on grass (or a night's dark, the figure dimmed as the map's night
## shade dims it and the enchanted piece's light as map_fx draws it, roughly).
func _pair(a: Image, b: Image, night: bool) -> Image:
	a.convert(Image.FORMAT_RGBA8)
	b.convert(Image.FORMAT_RGBA8)
	var cell := (GearArt.W + 4) * scale
	var hgt := (GearArt.H + 2) * scale
	var img := Image.create(cell * 2, hgt, false, Image.FORMAT_RGBA8)
	for y in hgt:
		for x in cell * 2:
			var g := GRASS if ((x / scale) + (y / scale)) % 7 != 0 else GRASS_DARK
			img.set_pixel(x, y, NIGHT if night else g)
	for k in 2:
		var src: Image = a if k == 0 else b
		var ox := k * cell + 2 * scale
		var oy := hgt - 1 * scale - src.get_height() * scale
		for y in src.get_height():
			for x in src.get_width():
				var c := src.get_pixel(x, y)
				if c.a <= 0.0:
					continue
				if night and c.a < 0.95:   # (an edge of glow: drawn as light)
					c = Color(c.r, c.g, c.b, 1.0)
				elif night:
					c = Color(c.r * 0.35, c.g * 0.38, c.b * 0.5, c.a)
				img.fill_rect(Rect2i(ox + x * scale, oy + y * scale, scale, scale), img.get_pixel(ox + x * scale, oy + y * scale).blend(c))
	return img
