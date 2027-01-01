extends RefCounted
## 0.73: what people wear and hold, drawn on their figures (the designer's playtest note:
## "EQUIPMENT VISUALS on the character models (staff in hand, armour, shields; enchanted items
## glow)"). View only: the simulation never reads any of it.
##
## Every wearable or wieldable item may say how it shows in its definition's `look`
## {layer, shape, colour, trim} (schema `?look`, vocab LOOK_LAYERS). `layer` is where it goes:
## the hand (a weapon, a staff or idol, a tool at work), the arm (a shield), the head, the body
## (armour over the shirt), the back (a cloak or cape, a pack over it), the feet, the hands (mittens), the belt (a
## pouch). `shape` names a drawing in SHAPES: most are cut from the folk sheet the people are made
## of (Kenney's Roguelike Characters: its weapons, shields and caps sit on the same 16 x 16 grid as
## the bodies), a few are drawn here. `colour` recolours the shape about its own middle tone, as a
## shirt is dyed; `trim` is its second colour (a staff's stone, a cloak's collar). An item with no
## `look`, or a shape this file doesn't know, falls back to its layer's own shape (`look_of`), so a
## new item is never drawn as nothing.
##
## A dressed figure is 16 x (16 + RISE): the figure as it always was in the lower 16 rows, and RISE
## rows above it for what stands taller than a head (a pike, a longbow, a staff). Body armour and
## head-wear are laid inside the figure's own build (TileArt `inner`: over the shirt, under the
## hair; a helm in place of a hat); the rest over the slimmed figure, back to front. An enchanted
## piece is washed and edged in its enchantment's glow (the spell's `glow`), and map_fx lights it
## at night (MapView.dress_glows).

const TileArt := preload("res://view/tile_art.gd")
const Assets := preload("res://view/assets.gd")

const W := 16
const RISE := 4
const H := 16 + RISE

## Where the sheet's layers fall on the slimmed figure: its weapons are drawn in the left hand
## (one pixel in from the tile's edge), its shields on the right arm, both for the full-width
## body; the slimmed body (TileArt._slim) is two pixels narrower each side.
const HAND_SHIFT := Vector2i(TileArt.LAYER.x + 2, 0)
const ARM_SHIFT := Vector2i(TileArt.LAYER.x, 0)

## shape -> how it's drawn. "cell": a tile of the folk sheet; "rise": rows it stands taller by,
## made by repeating its row "split" (a pike's shaft below the head, a longbow's middle), its foot
## where it was; "gem": the top rows recoloured to the trim; "draw": drawn here instead (`_lay`). "colour" is the shape's own when the item says none.
const SHAPES := {
	# in the hand
	"club": {"layer": "hand", "cell": Vector2i(42, 4), "colour": "7a5230"},
	"spear": {"layer": "hand", "cell": Vector2i(44, 4), "rise": 2, "split": 4},
	"iron_spear": {"layer": "hand", "cell": Vector2i(49, 0), "rise": 2, "split": 4},
	"pike": {"layer": "hand", "cell": Vector2i(49, 0), "rise": 4, "split": 4},
	"axe": {"layer": "hand", "draw": "axe", "colour": "a8aeb4"},   # (the sheet's axes and hammers are a head as wide as a face)
	"hatchet": {"layer": "hand", "draw": "hatchet", "colour": "8a8478"},
	"maul": {"layer": "hand", "draw": "maul", "colour": "9098a0"},
	"blade": {"layer": "hand", "cell": Vector2i(44, 8)},
	"greatsword": {"layer": "hand", "cell": Vector2i(44, 6), "rise": 3, "split": 5},
	"glaive": {"layer": "hand", "draw": "glaive", "colour": "b8904a"},   # 0.95: a long pole, a curved blade at its top (the Oaksung Glaive)
	"knife": {"layer": "hand", "cell": Vector2i(44, 7)},
	"sickle": {"layer": "hand", "cell": Vector2i(44, 9)},
	"pick": {"layer": "hand", "cell": Vector2i(50, 1)},
	"hoe": {"layer": "hand", "cell": Vector2i(49, 1)},
	"bow": {"layer": "hand", "cell": Vector2i(52, 0)},
	"longbow": {"layer": "hand", "cell": Vector2i(53, 0), "rise": 3, "split": 8},
	"staff": {"layer": "hand", "cell": Vector2i(42, 0), "gem": 2, "rise": 2, "split": 6},
	"sling": {"layer": "hand", "draw": "sling", "colour": "6a4a2a"},
	"idol": {"layer": "hand", "draw": "idol", "colour": "8a7a5a"},
	"torch": {"layer": "hand", "draw": "torch", "colour": "6a4a2a"},
	"lantern": {"layer": "hand", "draw": "lantern", "colour": "4a4a4a"},
	"rod": {"layer": "hand", "draw": "rod", "colour": "8a6a3a"},
	"spindle": {"layer": "hand", "draw": "spindle", "colour": "a07a4a"},
	"frame": {"layer": "hand", "draw": "frame", "colour": "8a6a3a"},
	"tool": {"layer": "hand", "draw": "tool", "colour": "8a8a80"},
	# on the arm
	"shield": {"layer": "arm", "cell": Vector2i(34, 0)},
	"tower": {"layer": "arm", "cell": Vector2i(36, 0)},
	# on the head, on the body (inside the figure's build)
	"cap": {"layer": "head", "cell": Vector2i(30, 2), "colour": "8a9098"},
	"helm": {"layer": "head", "cell": Vector2i(28, 0)},
	"quilted": {"layer": "body", "cell": Vector2i(6, 3), "colour": "b8a47a"},
	"leather": {"layer": "body", "cell": Vector2i(9, 3), "colour": "7a5232"},
	"studded": {"layer": "body", "cell": Vector2i(9, 3), "colour": "5e3d24", "studs": true},   # 0.88: the leather's, darker, iron studs in its trim
	"plain": {"layer": "body", "draw": ""},   # clothes that are their own shirt: nothing over it
	# over the figure
	"cloak": {"layer": "back", "draw": "cloak", "colour": "6a6458"},
	"cape": {"layer": "back", "draw": "cape", "colour": "8a7a5a"},
	"pack": {"layer": "back", "draw": "pack", "colour": "8a7a66"},   # 1.6 (pikau_pack): a pack on the back, its straps over the shoulders in the trim
	"boots": {"layer": "feet", "draw": "boots", "colour": "5a4a3a"},
	"mittens": {"layer": "hands", "draw": "mittens", "colour": "a04a3a"},
	"pouch": {"layer": "belt", "draw": "pouch", "colour": "7a5a3a"},
	"strap": {"layer": "belt", "draw": "strap", "colour": "7a5a3a"},   # 0.92: a potion belt (systems/belt.gd): a strap at the waist, a flask on it
}
## A layer's own shape: what an item there with no look of its own (or a shape not in SHAPES) wears.
const LAYER_SHAPE := {"hand": "blade", "arm": "shield", "head": "cap", "body": "plain", "back": "cloak",
		"feet": "boots", "hands": "mittens", "belt": "pouch"}
## The order they're laid over the slimmed figure: the cloak first (its sides are behind), the
## weapon last.
const OVER := ["back", "feet", "hands", "belt", "arm", "hand"]
const INNER := ["body", "head"]
## How far toward its glow an enchanted piece is washed, and its edge's strength.
const GLOW_WASH := 0.35
const GLOW_EDGE := 0.8
## Where on a figure a piece's light sits, from the sprite's place (the middle of its tile; the figure
## is drawn 3 px above it), facing as drawn: map_fx lights an enchanted one there at night.
const ANCHOR := {"hand": Vector2(-6, -5), "arm": Vector2(4, -1), "head": Vector2(0, -9), "body": Vector2(0, -2),
		"back": Vector2(0, -3), "feet": Vector2(0, 4), "hands": Vector2(-6, 1), "belt": Vector2(2, 0)}

static var _defs = null
static var _looks := {}     # item -> resolved look {layer, shape, colour (Color), trim (Color), has_trim}
static var _tex := {}       # base key + dress key -> ImageTexture
static var made := 0        # dressed figures composed (the screen check counts them)


## The look an item is drawn with: its own `look`, else its layer's from what it is (`fallback`),
## with the shape's defaults filled in. {} for an item nothing shows of.
static func look_of(defs, item: String) -> Dictionary:
	if not is_same(_defs, defs):
		_defs = defs
		_looks = {}
	if _looks.has(item):
		return _looks[item]
	var out := {}
	if defs.has("items", item):
		var d: Dictionary = defs.get_def("items", item)
		var lk: Dictionary = d.get("look", {})
		if lk.is_empty():
			lk = fallback(d)
		if not lk.is_empty():
			var layer := String(lk.layer)
			var shape := String(lk.get("shape", ""))
			if not SHAPES.has(shape) or String(SHAPES[shape].layer) != layer:
				shape = String(LAYER_SHAPE.get(layer, ""))
			if shape != "":
				var sh: Dictionary = SHAPES[shape]
				out = {"layer": layer, "shape": shape, "colour": _colour(lk.get("colour", sh.get("colour", ""))), "trim": _colour(lk.get("trim", "")),
						"rise": int(sh.get("rise", 0))}
				if out.trim == null and d.has("caster") and d.caster.has("spell") and defs.has("spells", String(d.caster.spell)):
					out.trim = _colour(defs.get_def("spells", String(d.caster.spell)).get("glow", ""))   # an imbued staff's stone in its spell's light
	_looks[item] = out
	return out


static func _colour(hex) -> Variant:
	var t := String(hex)
	if t == "":
		return null
	return Color(t if t.begins_with("#") else "#" + t)


## What an item with no `look` is drawn as, from what it is: a staff or an idol, a bow or a sling,
## a two-handed or a one-handed blade, a shield (a tower for a big one), a cap, armour or plain
## clothes, a cloak, boots, mittens, a pouch, a tool. {} for anything not worn or held.
static func fallback(d: Dictionary) -> Dictionary:
	var tags: Array = d.get("tags", [])
	if d.has("caster"):
		return {"layer": "hand", "shape": "staff" if int(d.caster.get("hands", 1)) == 2 else "idol"}
	if d.has("weapon"):
		var two := int(d.weapon.get("hands", 1)) == 2
		if String(d.weapon.kind) == "ranged":
			return {"layer": "hand", "shape": "bow" if two else "sling"}
		return {"layer": "hand", "shape": "greatsword" if two else "blade"}
	if int(d.get("block", 0)) > 0:
		return {"layer": "arm", "shape": "tower" if int(d.block) >= 2 else "shield"}
	if "clothing" in tags:
		match String(d.get("slot", "")):
			"head":
				return {"layer": "head", "shape": "cap"}
			"cloak":
				return {"layer": "back", "shape": "cloak"}
			"feet":
				return {"layer": "feet", "shape": "boots"}
			"hands":
				return {"layer": "hands", "shape": "mittens"}
		return {"layer": "body", "shape": "quilted" if int(d.get("armour", 0)) > 0 else "plain"}
	if float(d.get("carry_mult", 1.0)) > 1.0 and float(d.get("load_slows", 1.0)) < 0.5:   # 1.6: worn, not pushed (TripKit.packs)
		return {"layer": "back", "shape": "pack"}
	if d.has("pouch") or String(d.get("slot", "")) == "pouch":
		return {"layer": "belt", "shape": "pouch"}
	if d.has("belt") or String(d.get("slot", "")) == "belt":   # 0.92
		return {"layer": "belt", "shape": "strap"}
	if "tool" in tags:
		return {"layer": "hand", "shape": "tool"}
	return {}


## Whether an item is something worn or held (what a `look` is for).
static func wearable(d: Dictionary) -> bool:
	return not fallback(d).is_empty()


## A figure dressed in `parts` ([[layer, item, glow]]: glow a Color, alpha 0 for none), from
## `build` (a Callable(inner: Dictionary) -> Image: the figure's own builder, TileArt's
## villager_image or player_image) and cached by `key` (the figure's own key and the dress's).
static func dressed(defs, key: String, parts: Array, build: Callable) -> ImageTexture:
	var got = _tex.get(key)
	if got != null:
		return got
	var inner := {}
	var inner_glows := []   # [layer image (full width), glow]
	for p: Array in parts:
		var layer := String(p[0])
		if not layer in INNER:
			continue
		var lk := look_of(defs, String(p[1]))
		var img := _cell_layer(lk)
		if img == null:
			continue
		if (p[2] as Color).a > 0.0:
			_wash(img, p[2])
			inner_glows.append([img, p[2]])
		inner[layer + "_layer"] = img
	var fig: Image = build.call(inner)
	var out := Image.create(W, H, false, Image.FORMAT_RGBA8)
	out.blit_rect(fig, Rect2i(0, 0, TileArt.TILE, TileArt.TILE), Vector2i(0, RISE))
	for ig in inner_glows:   # an enchanted cap or jerkin: its edge, where it meets the air
		var m := Image.create(TileArt.TILE, TileArt.TILE, false, Image.FORMAT_RGBA8)
		m.blend_rect(ig[0], Rect2i(0, 0, TileArt.TILE, TileArt.TILE), TileArt.LAYER)
		var on := Image.create(W, H, false, Image.FORMAT_RGBA8)
		on.blit_rect(TileArt._slim(m), Rect2i(0, 0, TileArt.TILE, TileArt.TILE), Vector2i(0, RISE))
		_edge(out, on, ig[1])
	for layer in OVER:
		for p: Array in parts:
			if String(p[0]) != layer:
				continue
			var lk := look_of(defs, String(p[1]))
			if lk.is_empty():
				continue
			var on := Image.create(W, H, false, Image.FORMAT_RGBA8)
			_lay(on, out, lk)
			if (p[2] as Color).a > 0.0:
				_wash(on, p[2])
			if layer == "back":   # a cloak's sides fall behind the figure, its mantle over the shoulders
				_behind(out, on)
			else:
				out.blend_rect(on, Rect2i(0, 0, W, H), Vector2i.ZERO)
			if (p[2] as Color).a > 0.0:
				_edge(out, on, p[2])
	var tex := ImageTexture.create_from_image(out)
	_tex[key] = tex
	made += 1
	return tex


## A sheet shape as a 16 x 16 layer, recoloured, the stone in its trim: for the inner layers
## (laid by TileArt on the full-width figure) and the cut ones over it.
static func _cell_layer(lk: Dictionary) -> Image:
	if lk.is_empty():
		return null
	var sh: Dictionary = SHAPES[String(lk.shape)]
	if not sh.has("cell") or TileArt._sheet(TileArt.FOLK) == null:
		return null
	if Assets.has("worn:" + String(lk.shape)):   # 1.4: an artist's, dyed only for an item with a colour of its own
		var theirs := Assets.image("worn:" + String(lk.shape))
		if lk.colour != null and lk.colour != _colour(sh.get("colour", "")):
			TileArt._tint(theirs, lk.colour)
		return theirs
	var img: Image = TileArt._cut(TileArt.FOLK, sh.cell)
	if lk.colour != null:
		var gem := int(sh.get("gem", 0))
		var top: Image = null
		if gem > 0:   # (the stone keeps its own colour through the dyeing)
			top = img.get_region(Rect2i(0, 0, TileArt.TILE, 1 + gem))
		TileArt._tint(img, lk.colour)
		if top != null:
			img.blit_rect(top, Rect2i(0, 0, TileArt.TILE, 1 + gem), Vector2i.ZERO)
	if bool(sh.get("studs", false)):   # 0.88: a studded jerkin: every third pixel of a staggered grid in the trim (iron)
		var stud: Color = lk.trim if lk.trim != null else Color("b4bac0")
		for y in range(0, TileArt.TILE, 2):
			for x in range((y / 2) % 2, TileArt.TILE, 3):
				var c := img.get_pixel(x, y)
				if c.a > 0.5:
					img.set_pixel(x, y, Color(stud, c.a))
	if int(sh.get("gem", 0)) > 0:
		var used := img.get_used_rect()
		var trim: Color = lk.trim if lk.trim != null else Color("8a6a3a")
		for y in range(used.position.y, used.position.y + int(sh.gem)):
			for x in TileArt.TILE:
				var c := img.get_pixel(x, y)
				if c.a > 0.5:
					img.set_pixel(x, y, Color(trim.lightened(0.25) if y == used.position.y else trim, c.a))
	return img


## 1.4: a shape as one picture an artist can redraw ("worn:axe"), in its own colours: a tile of the folk
## sheet's grid, or for one drawn here, where it lies on a figure W x H. Null for one with nothing to see.
static func shape_picture(shape: String) -> Image:
	var sh: Dictionary = SHAPES[shape]
	var lk := {"layer": sh.layer, "shape": shape, "colour": _colour(sh.get("colour", "")), "trim": null, "rise": 0}
	if sh.has("cell"):
		return _cell_layer(lk)
	if String(sh.draw) == "":
		return null
	var fig := Image.create(W, H, false, Image.FORMAT_RGBA8)
	fig.blit_rect(TileArt.villager_image(1), Rect2i(0, 0, W, W), Vector2i(0, RISE))
	var on := Image.create(W, H, false, Image.FORMAT_RGBA8)
	_lay(on, fig, lk)
	return on


## One piece laid on `on` (W x H, clear), reading `fig` (the figure so far) where it must.
static func _lay(on: Image, fig: Image, lk: Dictionary) -> void:
	var sh: Dictionary = SHAPES[String(lk.shape)]
	var layer := String(lk.layer)
	if sh.has("cell"):
		var img := _cell_layer(lk)
		if img == null:
			return
		var rise := int(lk.rise)
		var at := Vector2i(0, RISE) + (HAND_SHIFT if layer == "hand" else (ARM_SHIFT if layer == "arm" else TileArt.LAYER))
		if rise > 0:   # made taller at its split row, its foot where it was
			var split := int(sh.get("split", 8))
			var tall := Image.create(TileArt.TILE, TileArt.TILE + rise, false, Image.FORMAT_RGBA8)
			tall.blit_rect(img, Rect2i(0, 0, TileArt.TILE, split), Vector2i.ZERO)
			for k in rise:
				tall.blit_rect(img, Rect2i(0, split, TileArt.TILE, 1), Vector2i(0, split + k))
			tall.blit_rect(img, Rect2i(0, split, TileArt.TILE, TileArt.TILE - split), Vector2i(0, split + rise))
			img = tall
			at.y -= rise
		on.blend_rect(img, Rect2i(Vector2i.ZERO, img.get_size()), at)
		return
	if Assets.has("worn:" + String(lk.shape)):   # 1.4: an artist's, drawn where it lies on the figure
		var theirs := Assets.image("worn:" + String(lk.shape))
		if lk.colour != null and lk.colour != _colour(sh.get("colour", "")):
			TileArt._tint(theirs, lk.colour)
		on.blend_rect(theirs, Rect2i(0, 0, W, H), Vector2i.ZERO)
		return
	var c: Color = lk.colour if lk.colour != null else Color("7a6a5a")
	var t: Color = lk.trim if lk.trim != null else c.lightened(0.3)
	var dark := c.darkened(0.35)
	var y0 := RISE   # the figure's top row
	match String(sh.draw):
		"cloak", "cape":
			var long := 14 if String(sh.draw) == "cloak" else 11
			for y in range(7, long + 1):   # the sides, behind the arms
				on.set_pixel(1, y0 + y, dark if y == long else c)
				on.set_pixel(14, y0 + y, dark if y == long else c)
			for x in range(3, 13):   # the mantle over the shoulders
				on.set_pixel(x, y0 + 7, c.lightened(0.12))
			for x in [2, 3, 12, 13]:
				on.set_pixel(x, y0 + 8, c)
			for x in range(6, 10):   # the collar
				on.set_pixel(x, y0 + 7, t)
			on.set_pixel(7, y0 + 8, t.darkened(0.2))   # the clasp
		"pack":   # behind the figure, past the shoulder, and its straps down the front
			for y in range(4, 14):   # the most of it at one side, as they stand a little turned
				var ends := y == 4 or y == 13
				for x in range(10, 15 if ends else 16):
					if fig.get_pixel(x, y0 + y).a <= 0.5:
						on.set_pixel(x, y0 + y, dark if ends or x == 15 else (t if y < 8 else c))
			for y in range(7, 11):
				for x in [5, 10]:
					if fig.get_pixel(x, y0 + y).a > 0.5:
						on.set_pixel(x, y0 + y, t if y < 10 else t.darkened(0.25))
		"boots":
			for y in range(13, 16):
				for x in W:
					var f := fig.get_pixel(x, y0 + y)
					if f.a > 0.5 and (y >= 14 or f.get_luminance() < 0.3):
						on.set_pixel(x, y0 + y, c.darkened(0.3) if f.get_luminance() < 0.2 else c)
		"mittens":
			var skin := _skin(fig)
			for y in range(9, 15):
				for x in [1, 2, 3, 12, 13, 14]:
					var f := fig.get_pixel(x, y0 + y)
					if f.a > 0.5 and _near(f, skin):
						on.set_pixel(x, y0 + y, c if f.get_luminance() >= skin.get_luminance() - 0.02 else c.darkened(0.25))
		"strap":   # 0.92: across the waist over the figure, a buckle (the trim) and a red flask at the hip
			for x in range(3, 13):
				if fig.get_pixel(x, y0 + 10).a > 0.5:
					on.set_pixel(x, y0 + 10, c if x % 3 != 0 else c.darkened(0.2))
			on.set_pixel(7, y0 + 10, t)
			on.set_pixel(4, y0 + 11, Color("a8242a"))
			on.set_pixel(4, y0 + 12, Color("7a1a1e"))
		"pouch":
			on.set_pixel(10, y0 + 11, c)
			on.set_pixel(11, y0 + 11, c.lightened(0.15))
			on.set_pixel(10, y0 + 12, dark)
			on.set_pixel(11, y0 + 12, c)
		"sling":   # the cord over the shoulder, the pouch with its stone swinging by the hand
			for y in range(6, 12):
				on.set_pixel(2 if y > 8 else 3, y0 + y, c)
			on.set_pixel(1, y0 + 12, dark)
			on.set_pixel(2, y0 + 12, c)
			on.set_pixel(1, y0 + 13, c.lightened(0.2))
			on.set_pixel(2, y0 + 13, Color("9a948a"))
		"maul", "axe", "hatchet":   # a haft held at the side, its head beside the head, not over the face
			var top: int = {"maul": -2, "axe": -1, "hatchet": 4}[String(sh.draw)]
			var wood := Color("7a5230")
			for y in range(top + 1, 14):
				on.set_pixel(2, y0 + y, wood if y % 4 != 3 else wood.darkened(0.2))
			match String(sh.draw):
				"maul":   # a block of iron across the haft's top, three by two
					for x in range(1, 4):
						on.set_pixel(x, y0 + top, c.lightened(0.2))
						on.set_pixel(x, y0 + top + 1, dark)
				_:   # a blade on the outer side, its edge bright, a stub behind
					var tall := 3 if String(sh.draw) == "axe" else 2
					for y in range(top, top + tall):
						on.set_pixel(1, y0 + y, c)
						on.set_pixel(0, y0 + y, c.lightened(0.35))
					on.set_pixel(1, y0 + top + tall, dark)
					on.set_pixel(3, y0 + top + 1, dark)
					on.set_pixel(2, y0 + top, wood.darkened(0.2))
		"glaive":   # 0.95: a long grained shaft at the side up into the rise, a blade curving out from its top, its edge in the trim
			for y in range(-1, 15):
				on.set_pixel(2, y0 + y, c if y % 3 != 1 else dark)
			on.set_pixel(3, y0 - 1, dark)   # the collar where the blade is grown on
			on.set_pixel(1, y0 - 1, c.darkened(0.1))   # the blade's heel
			on.set_pixel(2, y0 - 2, c.lightened(0.2))
			on.set_pixel(1, y0 - 2, c.lightened(0.2))
			on.set_pixel(1, y0 - 3, c.lightened(0.3))
			on.set_pixel(2, y0 - 3, c.lightened(0.1))
			on.set_pixel(0, y0 - 3, t)
			on.set_pixel(0, y0 - 2, t.darkened(0.15))
			on.set_pixel(1, y0 - 4, t)
			on.set_pixel(2, y0 - 4, c.lightened(0.3))
		"idol":
			on.set_pixel(2, y0 + 9, t)
			on.set_pixel(1, y0 + 10, c)
			on.set_pixel(2, y0 + 10, c.lightened(0.15))
			on.set_pixel(3, y0 + 10, c)
			on.set_pixel(2, y0 + 11, dark)
		"torch":
			for y in range(6, 13):
				on.set_pixel(2, y0 + y, c if y < 11 or y > 12 else dark)
			on.set_pixel(2, y0 + 5, Color("e0601c"))
			on.set_pixel(1, y0 + 5, Color("ffb23f"))
			on.set_pixel(2, y0 + 4, Color("ffd23f"))
			on.set_pixel(3, y0 + 5, Color("e0601c"))
		"lantern":
			on.set_pixel(2, y0 + 9, dark)
			for y in range(10, 13):
				on.set_pixel(1, y0 + y, c)
				on.set_pixel(3, y0 + y, c)
				on.set_pixel(2, y0 + y, Color("ffd23f") if y < 12 else c)
		"rod":
			for y in range(1, 14):
				on.set_pixel(2 if y > 4 else 3, y0 + y - 1, c)
			for y in range(1, 8):
				on.set_pixel(4, y0 + y, Color(0.85, 0.85, 0.8, 0.6))
		"spindle":
			for y in range(8, 14):
				on.set_pixel(2, y0 + y, c)
			for x in range(1, 4):
				on.set_pixel(x, y0 + 12, dark)
			on.set_pixel(2, y0 + 7, t)
		"frame":
			for k in range(0, 4):
				on.set_pixel(k, y0 + 9, c)
				on.set_pixel(k, y0 + 12, c)
				on.set_pixel(0, y0 + 9 + k, c)
				on.set_pixel(3, y0 + 9 + k, c)
			on.set_pixel(1, y0 + 10, Color("e8dcc0"))
			on.set_pixel(2, y0 + 11, Color("e8dcc0"))
		"tool":
			for y in range(4, 15):
				if y != 11 and y != 12:
					on.set_pixel(2, y0 + y, Color("7a5230"))
			for x in range(1, 5):
				on.set_pixel(x, y0 + 4, c)
			on.set_pixel(1, y0 + 5, c.darkened(0.2))


## Laid behind the figure: only where the figure is clear (a cloak's sides), and over it where the
## layer is the mantle (rows the figure's shoulders are on).
static func _behind(fig: Image, on: Image) -> void:
	for y in H:
		for x in W:
			var c := on.get_pixel(x, y)
			if c.a <= 0.0:
				continue
			if fig.get_pixel(x, y).a <= 0.5 or (x >= 2 and x <= 13):
				fig.set_pixel(x, y, c)


## The face's own colour (the commonest in the middle of the head).
static func _skin(fig: Image) -> Color:
	var count := {}
	var best := Color(0.85, 0.65, 0.5)
	var most := 0
	for y in range(RISE + 3, RISE + 6):
		for x in range(6, 10):
			var c := fig.get_pixel(x, y)
			if c.a < 0.5:
				continue
			var k := c.to_html(false)
			count[k] = int(count.get(k, 0)) + 1
			if int(count[k]) > most:
				most = int(count[k])
				best = c
	return best


static func _near(a: Color, b: Color) -> bool:
	return absf(a.r - b.r) + absf(a.g - b.g) + absf(a.b - b.b) < 0.16 or (absf(a.h - b.h) < 0.05 and absf(a.s - b.s) < 0.15 and absf(a.v - b.v) < 0.2)


## An enchanted piece: its pixels washed toward the glow.
static func _wash(img: Image, glow: Color) -> void:
	for y in img.get_height():
		for x in img.get_width():
			var c := img.get_pixel(x, y)
			if c.a > 0.0:
				img.set_pixel(x, y, Color(c.lerp(glow.lightened(0.2), GLOW_WASH), c.a))


## ...and edged in it: every clear pixel of the figure touching the piece.
static func _edge(fig: Image, on: Image, glow: Color) -> void:
	var edge := Color(glow.lightened(0.15), GLOW_EDGE)
	var marks := []
	for y in H:
		for x in W:
			if fig.get_pixel(x, y).a > 0.0:
				continue
			for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
				var q: Vector2i = Vector2i(x, y) + d
				if q.x >= 0 and q.x < W and q.y >= 0 and q.y < H and on.get_pixel(q.x, q.y).a > 0.5:
					marks.append(Vector2i(x, y))
					break
	for p in marks:
		fig.set_pixel(p.x, p.y, edge)


## The key a dress is cached by: each part's layer, item and glow.
static func key_of(parts: Array) -> String:
	var bits := PackedStringArray()
	for p: Array in parts:
		var g: Color = p[2]
		bits.append("%s:%s%s" % [p[0], p[1], (":" + g.to_html(false)) if g.a > 0.0 else ""])
	return ",".join(bits)


## Where an enchanted piece's light sits on the sprite, by layer (map_fx; x mirrored for a figure
## facing left).
static func anchor(layer: String) -> Vector2:
	return ANCHOR.get(layer, Vector2.ZERO)
