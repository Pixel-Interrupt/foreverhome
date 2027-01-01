extends SceneTree
## Draws the item icons the icon pack has nothing for (0.18: an egg was an opal, hay a leaf,
## seed a gem, firewood a torch): original pixel art, 34 x 34 with a dark outline like the
## pack's, written to art/icons/FH_<item>.png. An item's definition names its icon as before.
##   godot --headless --path game --script res://tools/make_item_icons.gd
## Also FH_dried_mushrooms: the pack's mushroom, dried (browned and paled).
## `-- --only <name> ...` draws just those (0.68: a new icon without redrawing the rest).

const S := 34
const LINE := Color("2b1d14")

var img: Image


func _initialize() -> void:
	var only := OS.get_cmdline_user_args()
	if only.size() > 1 and only[0] == "--only":
		for name in only.slice(1):
			if STEEL.has(name):   # 1.2: a steel recolour alone
				_steel(name)
				continue
			if DYED.has(name):   # 1.3: a dyed cloth or garment alone
				_make(name, _dyed.bind(String(name)))
				continue
			if String(name).begins_with("written_plan_") and String(name).trim_prefix("written_plan_") in PLANS:   # 0.97: a building's plan alone
				_make(name, _plan_of.bind(String(name).trim_prefix("written_plan_")))
				continue
			_make(name, Callable(self, "_" + name))
		quit(0)
		return
	for name in ["egg", "hay", "barley_seed", "turnip_seed", "barley", "porridge", "firewood", "poles", "thatch", "milk", "hide", "cooked_egg", "handcart", "rabbit_pelt", "longbow",
			"wool", "yarn", "wool_cloth", "flax", "flax_seed", "linen_thread", "linen", "drop_spindle", "sapling", "berry_cutting",   # 0.54: textiles
			"stone_axe", "stone_pickaxe", "pickaxe", "stone_hoe", "hoe", "sickle",   # 0.54.2: tools in tiers (0.62.1: the stone sickle redrawn, below)
			"staff", "idol", "pike_haft", "pike", "greatsword", "maul",   # 0.58: caster weapons and two hands
			"wool_mittens",   # 0.61 (playtest: the mittens wore the yarn's icon, "it looks weird")
			"felt_boots",   # 0.62 (playtest: "Felt boots icon is the same as hide. Change it.")
			"tent",   # 0.62: a tent rolled for carrying (systems/tents.gd)
			# 0.62.1 (playtest: "make sure all items have unique icons - chest pieces and cloaks
			# currently share icons"): every item its own icon, FH_<item id>
			"wool_tunic", "quilted_jerkin", "hide_cloak", "wool_cloak", "wool_cape", "lined_cloak",
			"dried_meat", "smoked_meat", "smoked_fish", "dried_fish", "egg_posset", "stone_sickle", "staff_writing", "idol_writing", "poisoners_notes",
			"stone_rod", "iron_rod",   # 0.64: fishing rods
			"hemp_seed", "hemp_stalks", "retted_hemp", "hemp_pulp", "hemp_fibre", "paper", "ink", "paper_frame", "rope", "written_plan",   # 0.68: hemp, paper and ink, plans
			"linen_pouch", "hide_purse", "iron_bound_purse",   # 0.68: coin pouches
			"fescue_seed",   # 0.68: fescue for hay in a pen
			"tower_shield", "spell_scroll",   # 0.69.1: the tower shield; a spell in writing
			"written_map",   # 0.76: a map in ink
			"butter", "cheese", "leather", "leather_jerkin",   # 0.70: cows and pigs (0.79: manure is gone)
			"oats_seed", "oats", "rye_seed", "rye", "rice_seed", "rice", "cabbage_seed", "cabbage",
			"onion_seed", "onion", "carrot_seed", "carrot", "rye_bread", "pottage",   # 0.70: the new crops (the carrot its own: roots keep the pack's)
			"salt",   # 0.77: salt, for salting the earth
			"stone_hammer", "hammer",   # 0.85: hammers, for building
			"ashroot_seed", "ashroot",   # 0.86: the ash crop, grown only in hollowed ground (sim/systems/hollow.gd)
			"salted_meat", "salted_fish",   # 0.87: salt cures meat and fish (sim/systems/preserve.gd)
			"studded_jerkin",   # 0.88: a leather jerkin riveted with iron at the forge
			"healing_draught",   # 0.89: a draught for a fight
			"snare",   # 0.91: a snare for small game
			"hide_belt", "leather_belt",   # 0.92: potion belts
			"ironwood_spear", "heartwood_mace", "bark_armour", "oaksung_glaive", "oaksung_longbow",   # 0.95: Oaksinging's sung works
			"silver_ore", "silver_ingot", "coin_die",   # 0.97: minting (sim/systems/mint.gd)
			"handaxe",   # 1.3: a one-handed axe
			"lantern_staff",   # 0.98: Oaksinging's lantern-staff, sung from a living tree
			"chest",   # 0.99: a personal chest, carried (sim/systems/chest.gd)
			"fur_hood", "pelt_cloak", "hazelnuts",   # 1.1: Hunting & Foraging (rabbit fur for winter; nuts that keep)
			"net", "fish_trap",   # 1.1: a fishing net; a fish trap of withies
			"hide_boots", "leather_boots", "hide_gloves", "leather_gloves",   # 1.5
			"apples", "plums", "dried_plums", "apple_graft", "plum_graft",   # 1.5: fruit trees
			"sumpter_pack",   # 1.2: a travel pack of poles and hide
			"pikau",   # 1.6: a small pack of rabbit fur
			"woad", "madder", "weld", "woad_seed", "madder_seed", "weld_seed", "wall_hanging"]:   # 1.3: the dye plants, their seed, a wall hanging
		_make(name, Callable(self, "_" + name))
	for name: String in DYED:   # 1.3: each base dyed blue, red, and yellow
		_make(name, _dyed.bind(name))
	for spell: String in SPELLS:   # 0.62.1: a staff and an idol for each spell, its colour and its sign
		_make("staff_" + spell, _staff_of.bind(spell))
		_make("idol_" + spell, _idol_of.bind(spell))
	for plan: String in PLANS:   # 0.62.1: a written plan for each building, its picture on the parchment
		_make("written_plan_" + plan, _plan_of.bind(plan))
	var m := Image.load_from_file(ProjectSettings.globalize_path("res://art/icons/I_C_Mushroom.png"))
	m.convert(Image.FORMAT_RGBA8)
	for y in m.get_height():
		for x in m.get_width():
			var c := m.get_pixel(x, y)
			if c.a > 0.0 and c.get_luminance() > 0.12:
				var g := c.get_luminance()
				m.set_pixel(x, y, Color(0.36 + 0.5 * g, 0.26 + 0.42 * g, 0.16 + 0.3 * g, c.a))
	m.save_png(ProjectSettings.globalize_path("res://art/icons/FH_dried_mushrooms.png"))
	# 0.46: the rare berries. FH_emberberry: the pack's cherry, its fruit turned to coals
	# (orange-amber, the stem left green); FH_moonberry: the pack's grapes, paled to silver-blue.
	var ember := Image.load_from_file(ProjectSettings.globalize_path("res://art/icons/I_C_Cherry.png"))
	ember.convert(Image.FORMAT_RGBA8)
	for y in ember.get_height():
		for x in ember.get_width():
			var c := ember.get_pixel(x, y)
			if c.a > 0.0 and c.r > c.g + 0.15 and c.r > c.b:
				ember.set_pixel(x, y, Color(minf(1.0, c.r * 1.05 + 0.08), minf(1.0, c.g + 0.45 * c.r), c.b * 0.5, c.a))
	ember.save_png(ProjectSettings.globalize_path("res://art/icons/FH_emberberry.png"))
	var moon := Image.load_from_file(ProjectSettings.globalize_path("res://art/icons/I_C_Grapes.png"))
	moon.convert(Image.FORMAT_RGBA8)
	for y in moon.get_height():
		for x in moon.get_width():
			var c := moon.get_pixel(x, y)
			if c.a > 0.0 and c.b > c.g and c.r > c.g and c.get_luminance() > 0.08:
				var g := c.get_luminance()
				moon.set_pixel(x, y, Color(0.5 + 0.55 * g, 0.58 + 0.5 * g, 0.72 + 0.4 * g, c.a))
	moon.save_png(ProjectSettings.globalize_path("res://art/icons/FH_moonberry.png"))
	# FH_deathcap: the pack's mushroom, its cap paled to a sickly white-green.
	var cap := Image.load_from_file(ProjectSettings.globalize_path("res://art/icons/I_C_Mushroom.png"))
	cap.convert(Image.FORMAT_RGBA8)
	for y in cap.get_height():
		for x in cap.get_width():
			var c := cap.get_pixel(x, y)
			if c.a > 0.0 and c.get_luminance() > 0.12:
				var g := c.get_luminance()
				cap.set_pixel(x, y, Color(0.55 + 0.42 * g, 0.62 + 0.4 * g, 0.5 + 0.36 * g, c.a))
	cap.save_png(ProjectSettings.globalize_path("res://art/icons/FH_deathcap.png"))
	for name: String in STEEL:   # 1.2: steel, each its iron one recoloured
		_steel(name)
	quit(0)


## 1.2: steel and its tools and blades, each the iron one's picture with its metal turned a cooler
## blue-grey steel (the pack's pale lavender iron darkened toward it, our own blue-grey iron
## brightened and polished): the same thing a step up, told apart at a glance. Item: [the iron
## icon, how far the metal's brightness moves].
const STEEL := {
	"steel": ["I_SilverBar", -0.14],
	"steel_axe": ["W_Axe001", -0.14],
	"steel_knife": ["W_Dagger001", -0.22],
	"steel_pickaxe": ["FH_pickaxe", 0.2],
	"steel_hoe": ["FH_hoe", 0.2],
	"steel_sickle": ["FH_sickle", 0.2],
	"steel_hammer": ["FH_hammer", 0.2],
}


func _steel(name: String) -> void:
	var src: String = STEEL[name][0]
	var lift: float = STEEL[name][1]
	var im := Image.load_from_file(ProjectSettings.globalize_path("res://art/icons/%s.png" % src))
	im.convert(Image.FORMAT_RGBA8)
	for y in im.get_height():
		for x in im.get_width():
			var c := im.get_pixel(x, y)
			# the metal: greys and whites, or the blue-to-lavender of the pack's blades; not the
			# outline (dark), nor a haft or binding (warm browns and golds)
			var metal := c.a > 0.0 and c.v > 0.25 and (c.s < 0.14 or (c.h > 0.5 and c.h < 0.8))
			if not metal:
				continue
			if c.v > 0.93 and c.s < 0.1:   # a glint stays a glint, just cooler
				im.set_pixel(x, y, Color.from_hsv(0.58, 0.08, minf(1.0, c.v + maxf(lift, 0.0)), c.a))
			else:
				im.set_pixel(x, y, Color.from_hsv(0.59, 0.3, clampf(c.v + lift, 0.2, 1.0), c.a))
	im.save_png(ProjectSettings.globalize_path("res://art/icons/FH_%s.png" % name))


## 1.3 (sim/systems/dyes.gd): the dyes' colours, [base, lit, shade], and every dyed thing: [its base, its dye].
const DYE := {"blue": ["3d5c9e", "6a88c8", "22386a"], "red": ["b0202e", "e0505a", "6a0c16"], "yellow": ["d0a020", "f0d060", "8a6410"]}
const DYED := {
	"blue_peasant_clothes": ["peasant_clothes", "blue"], "red_peasant_clothes": ["peasant_clothes", "red"], "yellow_peasant_clothes": ["peasant_clothes", "yellow"],
	"blue_wool_tunic": ["wool_tunic", "blue"], "red_wool_tunic": ["wool_tunic", "red"], "yellow_wool_tunic": ["wool_tunic", "yellow"],
	"blue_wool_cloak": ["wool_cloak", "blue"], "red_wool_cloak": ["wool_cloak", "red"], "yellow_wool_cloak": ["wool_cloak", "yellow"],
	"blue_wool_cape": ["wool_cape", "blue"], "red_wool_cape": ["wool_cape", "red"], "yellow_wool_cape": ["wool_cape", "yellow"],
	"blue_lined_cloak": ["lined_cloak", "blue"], "red_lined_cloak": ["lined_cloak", "red"], "yellow_lined_cloak": ["lined_cloak", "yellow"],
	"blue_quilted_jerkin": ["quilted_jerkin", "blue"], "red_quilted_jerkin": ["quilted_jerkin", "red"], "yellow_quilted_jerkin": ["quilted_jerkin", "yellow"],
	"blue_wool_mittens": ["wool_mittens", "blue"], "red_wool_mittens": ["wool_mittens", "red"], "yellow_wool_mittens": ["wool_mittens", "yellow"],
	"blue_felt_boots": ["felt_boots", "blue"], "red_felt_boots": ["felt_boots", "red"], "yellow_felt_boots": ["felt_boots", "yellow"],
}
## 1.6 (dye_the_garment): the plain garment's own picture, its wool or linen in the dye: {its colour: which of the
## dye's (0 base, 1 lit, 2 shade), how much darker}. Linings, cuffs, laces, hide, and brooches stay as they are.
const TAKES := {
	"wool_cloak": {"4f6f3a": [0, 0.0], "6e9150": [1, 0.0], "34492a": [2, 0.0], "1e2a16": [2, 0.45]},
	"wool_cape": {"8c8474": [0, 0.0], "aea692": [1, 0.0], "645d50": [2, 0.0], "766e60": [2, -0.2], "2c2822": [2, 0.5]},
	"lined_cloak": {"6b5442": [0, 0.0], "8b7058": [1, 0.0], "463628": [2, 0.0], "221812": [2, 0.6]},
	"quilted_jerkin": {"ddd0a8": [0, -0.3], "f2ead2": [1, -0.3], "a08c5c": [0, 0.1], "8a7448": [2, 0.0]},
	"wool_mittens": {"b4743e": [0, 0.0], "d89a60": [1, 0.0], "8a5430": [2, 0.0]},
	"felt_boots": {"7d705f": [0, 0.0], "a39580": [1, 0.0], "5e5446": [2, 0.0], "958774": [0, -0.15], "b8aa94": [1, -0.2]},
}


func _dyed(name: String) -> void:
	var base: String = DYED[name][0]
	var pal: Array = DYE[DYED[name][1]]
	var c := Color(String(pal[0]))
	var lit := Color(String(pal[1]))
	var dark := Color(String(pal[2]))
	var trim := Color("f2e6c0") if DYED[name][1] != "yellow" else Color("3d5c9e")   # embroidery: cream, blue on yellow
	if TAKES.has(base):
		call("_" + base)
		for y in S:
			for x in S:
				var how = TAKES[base].get(img.get_pixel(x, y).to_html(false)) if img.get_pixel(x, y).a > 0.0 else null
				if how != null:
					var to := Color(String(pal[how[0]]))
					img.set_pixel(x, y, to.darkened(how[1]) if how[1] >= 0.0 else to.lightened(-how[1]))
		return
	match base:
		"peasant_clothes":   # a short smock, short sleeves, worked at the neck and hem
			_line(11, 8, 5, 16, c, 5)
			_line(23, 8, 29, 16, c, 5)
			_poly([Vector2(11, 5), Vector2(23, 5), Vector2(25, 9), Vector2(25, 26), Vector2(9, 26), Vector2(9, 9)], c)
			_box(10, 7, 2, 18, lit)
			_box(23, 9, 2, 16, dark)
			_ell(17, 5.5, 3.5, 2, dark)
			_box(9, 24, 17, 2, trim)
			_box(13, 7, 9, 1, trim)
			_box(11, 27, 5, 5, dark)   # the trousers' legs below
			_box(18, 27, 5, 5, dark)
		"wool_tunic":   # the wool tunic's shape, dyed, worked at the hem and cuffs
			_line(11, 8, 4, 24, c, 5)
			_line(23, 8, 30, 24, c, 5)
			_line(10, 8, 3, 23, lit, 1)
			_box(2, 23, 5, 3, trim)
			_box(28, 23, 5, 3, trim)
			_poly([Vector2(11, 4), Vector2(23, 4), Vector2(26, 9), Vector2(27, 31), Vector2(7, 31), Vector2(8, 9)], c)
			_box(10, 6, 2, 23, lit)
			_box(23, 8, 2, 22, dark)
			_ell(17, 4.5, 3.5, 2, dark)
			_box(16, 5, 2, 6, dark)
			_box(8, 18, 19, 2, Color("d9c08a"))
			_box(7, 28, 20, 3, trim)


func _woad() -> void:   # a rosette of long blue-green leaves
	for p in [[17, 30, 6, 6], [17, 30, 28, 8], [17, 30, 4, 18], [17, 30, 30, 20], [17, 30, 13, 4], [17, 30, 22, 5], [17, 30, 17, 3]]:
		_line(p[0], p[1], p[2], p[3], Color("4a7a78"), 3)
	for p in [[17, 30, 6, 6], [17, 30, 28, 8], [17, 30, 13, 4], [17, 30, 22, 5]]:
		_line(p[0], p[1], p[2] + 1, p[3] + 1, Color("8ab8b0"), 1)
	_ell(17, 29, 3, 2, Color("3a5a3a"))


func _madder() -> void:   # a bundle of red roots, tied, a sprig of leaves at the top
	for i in 7:
		var x := 10 + i * 2
		_line(x, 10, x + (i - 3) * 1.2, 30, Color("a83a2a") if i % 2 == 0 else Color("c85a40"), 2)
	_box(9, 13, 17, 3, Color("8a5a2b"))
	_box(9, 13, 17, 1, Color("b07a40"))
	for p in [[12, 5], [17, 3], [22, 5], [15, 8], [20, 8]]:
		_ell(p[0], p[1], 2.4, 1.4, Color("4f7a2a"))


func _weld() -> void:   # a tall spike of tiny yellow-green flowers
	_line(17, 31, 17, 3, Color("6a8a34"), 2)
	for y in range(4, 24, 2):
		var w := 2.0 + float(y - 4) * 0.15
		_ell(17, y, w, 1.4, Color("c8c040"))
		_px(17 - int(w), y, Color("eee070"))
	for p in [[17, 26, 9, 22], [17, 28, 25, 24]]:
		_line(p[0], p[1], p[2], p[3], Color("4f7a2a"), 2)


func _woad_seed() -> void:   # black winged pods, hanging
	for p in [[9, 9], [17, 6], [26, 10], [12, 18], [22, 17], [8, 27], [17, 25], [26, 26]]:
		_ell(p[0], p[1], 2.2, 3.6, Color("2a2030"))
		_ell(p[0] - 0.5, p[1] - 0.6, 1.2, 2.4, Color("5a4a60"))
		_px(p[0], p[1] - 4, Color("6a8a34"))


func _madder_seed() -> void:   # round black berries
	for p in [[11, 8], [20, 7], [27, 12], [8, 16], [16, 15], [24, 20], [11, 25], [19, 27]]:
		_ell(p[0], p[1], 2.6, 2.6, Color("1e1418"))
		_px(p[0] - 1, p[1] - 1, Color("8a6a80"))


func _weld_seed() -> void:   # tiny dark seeds in a little heap
	_ell(17, 24, 11, 6, Color("4a3a22"))
	for p in [[10, 23], [14, 21], [18, 20], [22, 22], [25, 25], [12, 26], [17, 25], [21, 27], [15, 18], [19, 17]]:
		_px(p[0], p[1], Color("9a8a52"))


func _wall_hanging() -> void:   # a woven hanging on a rod, in bands of blue, red, and yellow, fringed
	_box(4, 4, 26, 2, Color("8a5a2b"))
	_box(4, 4, 26, 1, Color("b07a40"))
	var bands := [Color("3d5c9e"), Color("b0202e"), Color("d0a020"), Color("3d5c9e"), Color("b0202e")]
	for i in bands.size():
		_box(7, 6 + i * 4, 20, 4, bands[i])
	for x in range(8, 26, 4):   # a woven diamond down each band
		for i in bands.size():
			_px(x + 1, 7 + i * 4, Color("f2e6c0"))
			_px(x, 8 + i * 4, Color("f2e6c0"))
			_px(x + 2, 8 + i * 4, Color("f2e6c0"))
	for x in range(7, 27, 2):   # the fringe
		_box(x, 26, 1, 4, Color("d9c08a"))


func _make(name: String, draw: Callable) -> void:
	img = Image.create(S, S, false, Image.FORMAT_RGBA8)
	draw.call()
	_outline()
	img.save_png(ProjectSettings.globalize_path("res://art/icons/FH_%s.png" % name))


# --- drawing ---------------------------------------------------------------------------------

func _px(x: int, y: int, c: Color) -> void:
	if x >= 0 and y >= 0 and x < S and y < S:
		img.set_pixel(x, y, c)


func _ell(cx: float, cy: float, rx: float, ry: float, c: Color) -> void:
	for y in range(int(cy - ry) - 1, int(cy + ry) + 2):
		for x in range(int(cx - rx) - 1, int(cx + rx) + 2):
			var dx := (x + 0.5 - cx) / rx
			var dy := (y + 0.5 - cy) / ry
			if dx * dx + dy * dy <= 1.0:
				_px(x, y, c)


func _poly(points: Array, c: Color) -> void:   # a filled polygon, by pixel centres
	var pts := PackedVector2Array(points)
	for y in S:
		for x in S:
			if Geometry2D.is_point_in_polygon(Vector2(x + 0.5, y + 0.5), pts):
				_px(x, y, c)


func _ring(cx: float, cy: float, r: float, w: float, c: Color) -> void:
	for y in S:
		for x in S:
			var d := Vector2(x + 0.5 - cx, y + 0.5 - cy).length()
			if d <= r and d > r - w:
				_px(x, y, c)


## Recolour what is drawn in one colour (`from`) by a rule: a texture laid on a filled shape.
func _pattern(from: Color, to: Color, rule: Callable) -> void:
	for y in S:
		for x in S:
			if img.get_pixel(x, y).is_equal_approx(from) and rule.call(x, y):
				img.set_pixel(x, y, to)


func _box(x: int, y: int, w: int, h: int, c: Color) -> void:
	for yy in range(y, y + h):
		for xx in range(x, x + w):
			_px(xx, yy, c)


func _line(x0: float, y0: float, x1: float, y1: float, c: Color, w := 1) -> void:
	var n := int(maxf(absf(x1 - x0), absf(y1 - y0))) + 1
	for i in n + 1:
		var t := float(i) / float(n)
		var x := int(round(lerpf(x0, x1, t)))
		var y := int(round(lerpf(y0, y1, t)))
		for dy in w:
			for dx in w:
				_px(x + dx - w / 2, y + dy - w / 2, c)


## A dark line round everything drawn, as the pack's icons have.
func _outline() -> void:
	var src := img.duplicate()
	for y in S:
		for x in S:
			if src.get_pixel(x, y).a > 0.0:
				continue
			for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
				var p: Vector2i = Vector2i(x, y) + d
				if p.x >= 0 and p.y >= 0 and p.x < S and p.y < S and src.get_pixel(p.x, p.y).a > 0.0:
					img.set_pixel(x, y, LINE)
					break


# --- the icons -------------------------------------------------------------------------------

func _egg() -> void:
	_ell(17, 19, 8.5, 10.5, Color("d9c7a3"))
	_ell(17, 15, 6.5, 7.5, Color("d9c7a3"))
	_ell(16, 18, 7.5, 9.5, Color("f1e5cb"))
	_ell(16, 14.5, 5.5, 6.5, Color("f1e5cb"))
	_ell(13.5, 13, 2.2, 3.2, Color("fffaf0"))
	_px(20, 24, Color("c9b48c"))
	_px(21, 22, Color("c9b48c"))


func _cooked_egg() -> void:  # a halved egg: the white, and the yolk in it
	_ell(17, 18, 11.5, 9.5, Color("d9cdb4"))
	_ell(16.5, 17.5, 10.5, 8.5, Color("fbf7ec"))
	_ell(17, 18, 5.2, 4.6, Color("d99a1e"))
	_ell(16.5, 17.5, 4.4, 3.8, Color("f2c230"))
	_ell(15, 16, 1.4, 1.1, Color("fbe58a"))
	_px(24, 22, Color("d9cdb4"))
	_px(9, 21, Color("d9cdb4"))


func _hay() -> void:
	var base := Color("d8b343")
	_box(4, 12, 26, 12, base)
	_box(3, 14, 1, 8, base)
	_box(30, 14, 1, 8, base)
	for i in 9:  # strands
		_line(4, 13 + i * 1.3, 29, 12.5 + i * 1.3 + (1 if i % 2 == 0 else -1), Color("b98f2c") if i % 2 == 0 else Color("f0d874"))
	_box(4, 22, 26, 2, Color("a87f26"))
	for x in [2, 31]:  # frayed ends
		for y in [13, 16, 19, 22]:
			_px(x, y, Color("f0d874"))
	_box(14, 11, 3, 14, Color("8a5a2b"))  # the tie
	_box(14, 11, 1, 14, Color("b07a40"))


func _grain(cx: float, cy: float, c: Color, tilt := 0.0) -> void:
	_ell(cx, cy, 2.6, 3.8, c.darkened(0.25))
	_ell(cx - 0.4, cy - 0.4, 2.0, 3.2, c)
	_px(int(cx) - 1, int(cy) - 2, c.lightened(0.45))
	_line(cx, cy - 2, cx + tilt, cy + 2, c.darkened(0.35))


func _barley_seed() -> void:
	var c := Color("dcb65a")
	for p in [[10, 11], [19, 9], [25, 16], [14, 19], [21, 23], [9, 25]]:
		_grain(p[0], p[1], c)


func _turnip_seed() -> void:
	for p in [[10, 10], [18, 8], [25, 13], [13, 17], [21, 19], [9, 24], [17, 26], [25, 24]]:
		_ell(p[0], p[1], 2.6, 2.6, Color("5a3443"))
		_ell(p[0] - 0.4, p[1] - 0.4, 2.0, 2.0, Color("86506a"))
		_px(p[0] - 1, p[1] - 1, Color("c090a8"))


func _barley() -> void:
	_line(9, 31, 19, 13, Color("b89232"), 2)  # the stalk
	_line(11, 28, 5, 22, Color("9aa040"))     # a leaf
	_line(12, 27, 6, 22, Color("7d8a30"))
	var c := Color("e2bd55")
	for i in 5:  # the ear: grains either side, up the stalk
		var t := i / 4.0
		var x := lerpf(17, 24, t)
		var y := lerpf(18, 6, t)
		_grain(x - 2.6, y + 1, c)
		_grain(x + 2.2, y - 0.5, c)
	_grain(26, 4.5, c)
	for a in [[22, 9, 29, 2], [25, 7, 31, 4], [20, 12, 26, 3], [27, 4, 32, 1]]:  # the awns
		_line(a[0], a[1], a[2], a[3], Color("f3dc8a"))


func _porridge() -> void:
	_ell(17, 18, 13, 9, Color("6b4423"))            # the bowl
	_box(3, 8, 28, 10, Color(0, 0, 0, 0))            # (cut the top half away)
	_ell(17, 18, 13, 4.2, Color("8a5a2b"))          # its rim
	_ell(17, 18, 11, 3.0, Color("ead9b0"))          # porridge
	_ell(15, 17.4, 5, 1.2, Color("f8eed0"))
	_box(8, 26, 18, 2, Color("54341a"))
	_px(21, 18, Color("c9b07a"))
	_px(12, 19, Color("c9b07a"))
	for y in [7, 10]:                               # steam
		_px(14, y, Color("f8eed0"))
		_px(15, y - 1, Color("f8eed0"))
		_px(20, y + 1, Color("f8eed0"))
		_px(21, y, Color("f8eed0"))


func _log(x: int, y: int, w: int) -> void:
	_box(x, y, w, 7, Color("7a4e2b"))
	_box(x, y, w, 2, Color("9a683a"))
	_box(x, y + 6, w, 1, Color("5a3a22"))
	for i in range(3, w - 4, 5):
		_px(x + i, y + 3, Color("5a3a22"))
		_px(x + i + 1, y + 4, Color("5a3a22"))
	_ell(x + w, y + 3.5, 2.6, 3.6, Color("e0c088"))  # the cut end
	_ell(x + w, y + 3.5, 1.2, 1.8, Color("b88f55"))


func _firewood() -> void:
	_log(4, 20, 22)
	_log(7, 12, 21)
	_log(3, 5, 20)


func _poles() -> void:
	for i in 3:
		var o := i * 5.0
		_line(4 + o, 30, 20 + o, 3, Color("8a6238"), 3)
		_line(4 + o, 29, 20 + o, 2, Color("b88a55"), 1)
	_line(8, 20, 24, 17, Color("5a3a22"), 2)  # tied


func _thatch() -> void:
	for i in 9:
		var x := 9 + i * 2
		var top := 3 + (i * 5) % 4
		_line(x, 30, x + (i - 4) * 0.5, top, Color("a8a658") if i % 2 == 0 else Color("cfc878"), 2)
	_box(8, 19, 19, 3, Color("8a5a2b"))
	_box(8, 19, 19, 1, Color("b07a40"))
	for i in 9:
		_px(9 + i * 2, 31, Color("8d8a44"))


func _milk() -> void:
	for y in range(11, 29):  # a pail, narrower at the foot
		var inset := int((y - 11) / 6.0)
		_box(7 + inset, y, 20 - 2 * inset, 1, Color("9a6b3d"))
		_px(7 + inset, y, Color("b88a55"))
		_px(26 - inset, y, Color("70492a"))
	for x in [12, 17, 22]:
		_line(x, 12, x - (1 if x < 17 else (-1 if x > 17 else 0)), 28, Color("7a5230"))
	_box(8, 15, 18, 2, Color("4a4a4a"))  # hoops
	_box(9, 24, 16, 2, Color("4a4a4a"))
	_ell(17, 11, 10, 3.2, Color("7a5230"))
	_ell(17, 11, 8.6, 2.2, Color("fbfbf3"))  # the milk
	_ell(15, 10.6, 3.5, 0.8, Color("ffffff"))
	_line(7, 10, 11, 3, Color("5a5a5a"))   # the handle
	_line(11, 3, 23, 3, Color("5a5a5a"))
	_line(23, 3, 27, 10, Color("5a5a5a"))


func _hide() -> void:
	var c := Color("a0683a")
	_ell(17, 17, 9, 11, c)
	for leg in [[8, 7], [26, 7], [7, 27], [27, 27]]:  # four legs, stretched out
		_line(17 + (leg[0] - 17) * 0.5, 17 + (leg[1] - 17) * 0.5, leg[0], leg[1], c, 4)
	_ell(17, 5.5, 3, 2.5, c)       # the neck
	_ell(17, 29, 2, 2.5, c)        # the tail
	_ell(17, 17, 6, 8, Color("c08a55"))
	_ell(16, 14, 3, 4, Color("d4a26c"))
	for p in [[12, 12], [22, 20], [14, 23], [21, 11]]:
		_px(p[0], p[1], Color("8a5630"))


## 0.48: a rabbit pelt: a small grey-brown skin, the ears still on, a pale belly.
func _rabbit_pelt() -> void:
	var c := Color("8a7a66")
	_ell(17, 19, 7, 9, c)
	for leg in [[10, 13], [24, 13], [10, 27], [24, 27]]:  # the legs, stretched out
		_line(17 + (leg[0] - 17) * 0.5, 19 + (leg[1] - 19) * 0.5, leg[0], leg[1], c, 3)
	_line(15, 10, 13, 3, c, 2)      # the ears
	_line(19, 10, 21, 3, c, 2)
	_ell(17, 10, 3, 2.5, c)         # the head
	_ell(17, 20, 4, 6, Color("c9bba6"))
	_ell(17, 29, 2, 2, Color("efe8dc"))   # the scut
	for p in [[13, 16], [21, 22], [15, 24], [20, 15]]:
		_px(p[0], p[1], Color("6a5c4a"))


## 1.1 (hf_pelts): a fur hood: a rounded cowl of grey-brown rabbit fur, the face opening dark,
## a pale fur rim about it, ties hanging below.
func _fur_hood() -> void:
	var fur := Color("8a7a66")
	var lit := Color("a8987e")
	var dark := Color("5e5244")
	_ell(17, 15, 11, 11, fur)                # the hood
	_poly([Vector2(7, 18), Vector2(27, 18), Vector2(30, 29), Vector2(4, 29)], fur)   # over the shoulders
	_ell(13, 10, 4, 5, lit)                  # light on the crown
	_ell(17, 17, 6, 7, Color("efe8dc"))      # the pale fur rim
	_ell(17, 17.5, 4.5, 5.5, Color("2a1f18"))   # the face opening
	for p in [[9, 13], [25, 14], [8, 23], [26, 24], [21, 7], [12, 26]]:   # the fur's tufts
		_px(p[0], p[1], dark)
		_px(p[0] + 1, p[1], dark)
	_line(14, 24, 13, 31, Color("c9bba6"))   # the ties
	_line(20, 24, 21, 31, Color("c9bba6"))


## 1.1 (hf_pelts): a pelt cloak: rabbit skins sewn edge to edge into a cloak, the seams showing as a
## patchwork of greys and browns, pale fur at the collar.
func _pelt_cloak() -> void:
	var tones := [Color("8a7a66"), Color("9a8a72"), Color("7a6c5a"), Color("a29680")]
	_poly([Vector2(12, 6), Vector2(22, 6), Vector2(26, 10), Vector2(30, 31), Vector2(4, 31), Vector2(8, 10)], tones[0])
	for row in 4:   # the pelts, a patchwork in rows
		for col in 4:
			var x := 6 + col * 6 + (row % 2) * 3
			var y := 11 + row * 5
			_box(x, y, 5, 4, tones[(row + col) % tones.size()])
	_poly([Vector2(4, 31), Vector2(8, 10), Vector2(6, 10), Vector2(2, 31)], Color("8a7a66"))
	_poly([Vector2(17, 11), Vector2(18, 31), Vector2(16, 31)], Color("2a1f18"))   # just parted at the front
	for x in range(5, 30, 3):   # the seams' stitches along the hem
		_px(x, 30, Color("5e5244"))
	_ell(17, 7.5, 9, 3.5, Color("efe8dc"))   # the fur collar
	for x in range(9, 26):
		_box(x, 9, 1, 1 + (x * 3 + 1) % 3, Color("efe8dc") if x % 2 == 0 else Color("d8ccb4"))
	_box(16, 10, 3, 2, Color("6a4a2a"))      # a wooden toggle


## 1.1 (hf_nuts): a handful of hazelnuts: brown shells, pale bases, a leafy husk on one.
func _hazelnuts() -> void:
	var shell := Color("9a6634")
	var lit := Color("c08a4e")
	var base := Color("d8c098")
	for n in [[11, 21], [22, 22], [16, 14], [17, 25]]:
		_ell(n[0], n[1], 5, 5, shell)
		_ell(n[0] - 1.5, n[1] - 1.5, 1.8, 1.8, lit)
		_ell(n[0], n[1] + 3, 3, 1.6, base)   # the pale base where it sat in the husk
		_px(n[0], n[1] - 5, Color("5e3b1f"))     # the tip
	_poly([Vector2(18, 10), Vector2(28, 6), Vector2(30, 12), Vector2(22, 14)], Color("6f8a3a"))   # a husk's leaf
	_line(19, 11, 28, 8, Color("4f6a2a"))


## 0.35: a written plan: a sheet of parchment, rolled at both ends, with a house drawn on it.
## 0.62.1: the parchment alone; each plan and writing draws on it (`_plan_of`, the writings).
func _scroll() -> void:
	_box(7, 7, 20, 20, PAPER)
	_box(5, 6, 24, 3, PAPER_SHADE)     # the rolled top
	_box(5, 25, 24, 3, PAPER_SHADE)    # the rolled bottom


## 0.35: a handcart: a plank bed on a wheel, two handles out behind.
## 0.62: a tent rolled for carrying: a bundle of linen tied with two cords, its poles alongside.
func _tent() -> void:
	var linen := Color("efe6cf")
	var shade := Color("c9b98f")
	var pole := Color("8a6a48")
	var cord := Color("6b4523")
	_line(4, 25, 29, 7, pole, 2)        # the two poles, behind the roll
	_line(6, 28, 31, 10, pole, 2)
	_ell(16, 19, 11.5, 6.5, shade)      # the roll
	_ell(16, 18, 11.0, 5.5, linen)
	_ell(27, 18.5, 2.6, 6.0, shade)     # its rolled end
	_ell(27, 18.5, 1.3, 3.2, Color("a8987a"))
	_box(10, 13, 2, 12, cord)           # the cords
	_box(20, 12, 2, 13, cord)


## 0.99: a personal chest: a box of split poles with a rounded lid, two iron bands, and a brass clasp.
func _chest() -> void:
	var wood := Color("a8743e")
	var light := Color("c48d52")
	var dark := Color("6b4523")
	var iron := Color("4e4e58")
	_box(5, 16, 24, 12, wood)        # the box
	_box(5, 19, 24, 1, dark)         # the poles' seams
	_box(5, 23, 24, 1, dark)
	_ell(17, 14.5, 12.0, 4.5, light) # the lid
	_box(5, 14, 24, 2, light)
	_box(5, 16, 24, 1, dark)         # the lid's edge
	_box(9, 10, 2, 18, iron)         # the bands
	_box(23, 10, 2, 18, iron)
	_box(15, 15, 4, 5, Color("d8b04a"))   # the clasp
	_box(16, 17, 2, 2, dark)


## 1.2: a sumpter pack: two poles lashed into a frame, crossbars, a hide bundle strapped on, shoulder straps.
func _sumpter_pack() -> void:
	var pole := Color("8a6a48")
	var dark := Color("5e4630")
	var hide := Color("b58a5a")
	var hide_lit := Color("d0a676")
	var strap := Color("6b4523")
	_line(9, 31, 12, 3, pole, 2)        # the two poles of the frame
	_line(25, 31, 22, 3, pole, 2)
	_box(10, 6, 14, 2, dark)            # the crossbars, lashed
	_box(9, 27, 16, 2, dark)
	_ell(17, 17, 8.5, 8.0, hide)        # the hide bundle
	_ell(15.5, 14.5, 4.5, 3.5, hide_lit)
	_box(9, 12, 16, 2, strap)           # its straps
	_box(9, 20, 16, 2, strap)
	_line(13, 4, 11, 10, strap)         # shoulder loops over the top
	_line(21, 4, 23, 10, strap)


## 1.6 (pikau_pack): a pikau: a small round pack of rabbit fur (the pelt's own greys), a pale fur flap
## tied down, two shoulder straps.
func _pikau() -> void:
	var fur := Color("8a7a66")
	var lit := Color("a8987e")
	var dark := Color("6a5c4a")
	var pale := Color("c9bba6")
	_line(9, 11, 5, 17, dark, 2)           # the shoulder straps, looped out at each side
	_line(5, 17, 9, 25, dark, 2)
	_line(25, 11, 29, 17, dark, 2)
	_line(29, 17, 25, 25, dark, 2)
	_box(14, 4, 7, 2, dark)                # the loop it hangs by
	_box(13, 5, 2, 3, dark)
	_box(20, 5, 2, 3, dark)
	_box(9, 8, 17, 20, fur)                # the bag, its corners rounded
	_box(11, 28, 13, 2, fur)
	_box(11, 18, 4, 9, lit)
	_box(9, 8, 17, 8, pale)                # the flap over its mouth
	_box(11, 16, 13, 2, pale)
	_box(11, 7, 13, 1, pale)
	_box(16, 16, 2, 6, dark)               # its tie, with a toggle
	_box(15, 21, 4, 2, Color("efe8dc"))
	for p in [[20, 21], [23, 24], [13, 28], [19, 27], [10, 23], [23, 19]]:   # the fur's tufts
		_box(p[0], p[1], 1, 2, dark)
	for p in [[12, 11], [20, 10], [23, 13], [15, 13]]:
		_box(p[0], p[1], 1, 2, lit)


func _handcart() -> void:
	var wood := Color("a0703a")
	var dark := Color("6b4523")
	var iron := Color("5c5c66")
	_box(6, 13, 18, 8, wood)        # the bed
	_box(6, 13, 18, 2, dark)        # its rim
	_box(23, 15, 7, 2, dark)        # the handles
	_box(23, 18, 7, 2, dark)
	_ell(14.0, 23.5, 5.0, 5.0, iron)   # the wheel
	_ell(14.0, 23.5, 3.0, 3.0, wood)
	_ell(14.0, 23.5, 1.0, 1.0, iron)


## 0.54: a sapling: a slender stem with a few leafy sprays, its roots balled in earth and sacking.
func _sapling() -> void:
	var stem := Color("7a5532")
	var leaf := Color("4f7d36")
	var light := Color("7aa84e")
	var earth := Color("6b5238")
	var sack := Color("b8996a")
	_line(17, 25, 17, 5, stem, 2)          # the stem
	_line(17, 16, 11, 11, stem)            # two side shoots
	_line(17, 12, 23, 8, stem)
	for p in [[17, 5, 4.0, 3.0], [11, 10, 3.5, 2.6], [23, 7, 3.5, 2.6], [20, 14, 3.0, 2.2], [13, 16, 2.8, 2.0]]:
		_ell(p[0], p[1], p[2], p[3], leaf)
		_ell(p[0] - 0.8, p[1] - 0.6, p[2] * 0.45, p[3] * 0.45, light)
	_ell(17, 27.5, 7.5, 4.5, sack)         # the root ball, bound in sacking
	_ell(17, 25.5, 6.0, 2.0, earth)        # earth at its top
	_line(10, 28, 24, 28, Color("8f7448"))  # the cord


## 1.5: three apples, red with a yellow cheek, one with its leaf.
func _apples() -> void:
	for a in [[11, 14], [23, 15], [17, 23]]:
		_ell(a[0], a[1], 6.2, 5.8, Color("a8242a"))
		_ell(a[0] - 0.6, a[1] - 0.6, 5.2, 4.8, Color("d23a30"))
		_ell(a[0] - 2.0, a[1] - 1.6, 2.2, 2.2, Color("eda04a"))
		_px(a[0] - 3, a[1] - 3, Color("fbe3b0"))
		_line(a[0], a[1] - 4, a[0] + 1, a[1] - 8, Color("5e3b1f"))
	_ell(26, 7.5, 3.4, 1.8, Color("4f7d36"))
	_line(24, 8, 28, 7, Color("7aa84e"))


## 1.5: plums: four, dark purple with a bloom on them, a leaf over.
func _plums() -> void:
	for a in [[10, 16], [21, 13], [16, 24], [26, 22]]:
		_ell(a[0], a[1], 4.8, 5.8, Color("4a2468"))
		_ell(a[0] - 0.4, a[1] - 0.4, 3.9, 4.9, Color("74409c"))
		_ell(a[0] - 1.6, a[1] - 2.0, 1.4, 2.0, Color("a884c8"))
		_line(a[0] + 1, a[1] - 3, a[0] + 1, a[1] + 3, Color("5a2f7e"))
	_line(21, 8, 17, 4, Color("5e3b1f"))
	_line(10, 11, 17, 4, Color("5e3b1f"))
	_ell(23, 5.5, 4.2, 2.0, Color("4f7d36"))
	_line(20, 6, 26, 5, Color("7aa84e"))


## 1.5: dried plums: a heap of small, dark, wrinkled ones.
func _dried_plums() -> void:
	for a in [[12, 17], [22, 17], [17, 13], [8, 24], [17, 24], [26, 24]]:
		_ell(a[0], a[1], 4.8, 3.7, Color("2a1a2e"))
		_ell(a[0] - 0.4, a[1] - 0.5, 3.8, 2.7, Color("4c3050"))
		_line(a[0] - 2, a[1], a[0] + 2, a[1] + 1, Color("2a1a2e"))
		_line(a[0] - 2, a[1] - 2, a[0] + 1, a[1] - 2, Color("80607e"))


## 1.5: a graft: a cut shoot set in a cleft stock and bound, its roots in sacking; the blossom says whose.
func _graft(stem: Color, leaf: Color, bloom: Color) -> void:
	_line(17, 26, 17, 14, stem, 3)
	_line(17, 16, 15, 4, stem.lightened(0.25), 2)
	_line(16, 10, 22, 6, stem.lightened(0.25))
	_box(14, 14, 7, 5, Color("e0cf9a"))    # the binding where the two are joined
	for y in [15, 17]:
		_line(14, y, 20, y, Color("a8925c"))
	for p in [[12, 9, 3.0, 1.9], [23, 9, 3.0, 1.9]]:
		_ell(p[0], p[1], p[2], p[3], leaf)
	for p in [[15, 4], [23, 5]]:
		_ell(p[0], p[1], 2.8, 2.8, bloom)
		_px(p[0], p[1], Color("e6c34a"))
	_ell(17, 27.5, 7.0, 4.3, Color("b8996a"))
	_ell(17, 25.5, 5.4, 1.8, Color("6b5238"))
	_line(11, 28, 23, 28, Color("8f7448"))


func _apple_graft() -> void:
	_graft(Color("7a5532"), Color("5f9e64"), Color("f2a8bc"))


func _plum_graft() -> void:
	_graft(Color("4f3a34"), Color("5b7a5c"), Color("f6f6f2"))


## 0.54: berry cuttings: three cut canes, a leaf or two on each, tied with a twist of grass.
func _berry_cutting() -> void:
	var cane := Color("8a4a3a")
	var leaf := Color("4f7d36")
	var light := Color("7aa84e")
	for k in 3:
		var dx := (k - 1) * 4
		_line(14 + dx, 29, 18 + dx * 1.6, 5, cane, 2)
		_ell(18 + dx * 1.6 - 2, 9, 3.0, 2.0, leaf)
		_ell(18 + dx * 1.4 + 2, 15, 3.0, 2.0, leaf)
		_ell(18 + dx * 1.6 - 2.6, 8.6, 1.2, 0.8, light)
	_box(11, 22, 13, 2, Color("c9b46a"))   # the tie
	_px(20, 6, Color("b03048"))            # a last berry
	_px(21, 6, Color("e05a6a"))


## 0.52: a longbow: a long dark stave bent in a deep curve, its string straight tip to tip,
## a leather grip at the middle.
func _longbow() -> void:
	var wood := Color("7a4a24")
	var light := Color("a86e3a")
	var grip := Color("4a2e1a")
	var string := Color("e8e0c8")
	var a := Vector2(28.0, 3.0)
	var b := Vector2(4.0, 29.0)
	var c := Vector2(6.0, 6.0)
	_line(a.x, a.y, b.x, b.y, string)
	var n := 48
	for i in n + 1:
		var t := float(i) / float(n)
		var p := (1.0 - t) * (1.0 - t) * a + 2.0 * (1.0 - t) * t * c + t * t * b
		var w := 2 if t > 0.15 and t < 0.85 else 1
		for dy in w:
			for dx in w:
				_px(int(p.x) + dx, int(p.y) + dy, wood)
		_px(int(p.x), int(p.y), light)
	var m := 0.25 * a + 0.5 * c + 0.25 * b
	_box(int(m.x) - 1, int(m.y) - 1, 3, 3, grip)


# --- 0.54: textiles ------------------------------------------------------------------------------

func _wool() -> void:   # a clump of fleece: cream curls, lit from the top left
	for p in [[11, 20, 7, 6], [21, 20, 7, 6], [16, 14, 8, 6], [9, 14, 5, 4], [24, 14, 5, 4], [16, 23, 9, 5]]:
		_ell(p[0], p[1], p[2], p[3], Color("d8cfb8"))
	for p in [[11, 19, 6, 5], [21, 19, 6, 5], [16, 13, 7, 5], [9, 13, 4, 3], [24, 13, 4, 3], [16, 22, 8, 4]]:
		_ell(p[0] - 0.5, p[1] - 0.5, p[2], p[3], Color("f2ede0"))
	for p in [[10, 17], [14, 11], [19, 12], [22, 17], [13, 21], [18, 20], [24, 21], [8, 13]]:   # curls
		_px(p[0], p[1], Color("d8cfb8"))
		_px(p[0] + 1, p[1], Color("e2dac6"))
	_px(13, 10, Color("ffffff"))
	_px(8, 16, Color("ffffff"))


func _yarn() -> void:   # a ball of yarn and its loose end
	_ell(16, 17, 10, 10, Color("a86a3c"))
	_ell(15.5, 16.5, 9, 9, Color("c98a52"))
	for i in 5:   # the wound strands, crossing
		_line(7 + i * 2, 10 + i, 21 + i, 24 - i * 0.5, Color("a86a3c"))
		_line(10 + i * 3, 8 + i * 0.5, 9 + i, 25, Color("e0a870"))
	_ell(12, 12, 2.2, 1.6, Color("f0c490"))
	_line(24, 24, 28, 28, Color("c98a52"))
	_line(28, 28, 31, 27, Color("c98a52"))


func _wool_mittens() -> void:   # a pair of knitted mittens, thumbs out, cream ribbed cuffs
	for side: int in [0, 1]:
		var x0 := 4 + side * 13   # the left one a little higher than the right
		var y0 := 4 + side * 3
		var thumb := x0 + (0 if side == 0 else 11)
		_ell(thumb, y0 + 11, 2.4, 3.4, Color("8a5430"))   # the thumb, on the outer edge, standing clear
		_ell(thumb + (0.3 if side == 0 else -0.3), y0 + 10.6, 1.5, 2.5, Color("b4743e"))
		_ell(x0 + 6, y0 + 9, 5, 7.5, Color("8a5430"))   # the hand
		_ell(x0 + 5.6, y0 + 8.6, 4.1, 6.6, Color("b4743e"))
		for r in range(y0 + 4, y0 + 15, 3):   # the knit: rows of little vees
			for c in range(x0 + 3, x0 + 10, 2):
				_px(c, r, Color("8a5430"))
		_px(x0 + 4, y0 + 4, Color("d89a60"))
		_box(x0 + 1, y0 + 16, 10, 6, Color("d8cfb8"))   # the cuff
		_box(x0 + 1, y0 + 16, 10, 1, Color("f2ede0"))
		for c in range(x0 + 2, x0 + 11, 2):
			_box(c, y0 + 17, 1, 5, Color("b8ae96"))


func _felt_boots() -> void:   # a pair of felt boots, toes to the right: grey-brown felt, a turned-down top, hide soles
	const FELT := Color("7d705f")
	const FELT_LIT := Color("a39580")
	const FELT_DARK := Color("5e5446")
	for side: int in [0, 1]:
		var x0 := 3 + side * 15   # the left one a little higher than the right
		var y0 := 4 + side * 4
		_box(x0, y0 + 2, 7, 15, FELT)   # the leg
		_ell(x0 + 6.5, y0 + 18.2, 5.6, 3.4, FELT)   # the foot, its toe rounded
		_box(x0, y0 + 15, 6, 6, FELT)
		_box(x0 + 1, y0 + 4, 2, 12, FELT_LIT)   # lit from the top left
		_ell(x0 + 7, y0 + 16.8, 2.6, 1.2, FELT_LIT)   # the light along the instep
		_box(x0 + 5, y0 + 4, 2, 11, FELT_DARK)   # the far side of the leg in shade
		for r in range(y0 + 6, y0 + 15, 3):   # the felt's nap: a few darker flecks
			_px(x0 + 3, r, FELT_DARK)
		_box(x0 - 1, y0, 9, 4, Color("958774"))   # the top, turned down, a little wider than the leg
		_box(x0 - 1, y0, 9, 1, Color("b8aa94"))
		_box(x0 - 1, y0 + 3, 9, 1, FELT_DARK)
		_box(x0, y0 + 21, 12, 2, Color("6e4a2c"))   # the hide sole
		_box(x0 + 1, y0 + 21, 10, 1, Color("8a5630"))
		for c in range(x0 + 1, x0 + 12, 2):   # stitched to the felt
			_px(c, y0 + 20, Color("c9a86a"))


## 1.5 (hide_leather_hands_feet): a pair of boots to the shin, toes to the right.
func _boots15(base: Color, lit: Color, dark: Color, sole: Color) -> void:
	for side: int in [0, 1]:
		var x0 := 3 + side * 15
		var y0 := 3 + side * 4
		_box(x0, y0, 7, 18, base)   # the leg
		_ell(x0 + 6.5, y0 + 18.8, 5.6, 3.4, base)   # the foot
		_box(x0, y0 + 16, 6, 6, base)
		_box(x0 + 1, y0 + 2, 2, 14, lit)
		_ell(x0 + 7, y0 + 17.4, 2.6, 1.2, lit)
		_box(x0 + 5, y0 + 2, 2, 13, dark)
		_box(x0, y0 + 22, 12, 2, sole)


func _hide_boots() -> void:   # rough hide, the hair showing at the top, laced across
	_boots15(Color("9a7648"), Color("bd9a66"), Color("74552f"), Color("4e3520"))
	for side: int in [0, 1]:
		var x0 := 3 + side * 15
		var y0 := 3 + side * 4
		_box(x0 - 1, y0, 9, 3, Color("d8c8a4"))   # the hair, turned out
		for c in range(x0 - 1, x0 + 8, 2):
			_px(c, y0 + 3, Color("d8c8a4"))
		for r in range(y0 + 6, y0 + 16, 3):   # the lacing
			_line(x0, r, x0 + 6, r + 2, Color("e2d2aa"))


func _leather_boots() -> void:   # dark leather, a strap and buckle, a plain seam
	_boots15(Color("6b432a"), Color("95623f"), Color("4a2c1a"), Color("2f2018"))
	for side: int in [0, 1]:
		var x0 := 3 + side * 15
		var y0 := 3 + side * 4
		_box(x0, y0 + 12, 7, 2, Color("3a2416"))
		_box(x0 + 3, y0 + 12, 2, 2, Color("c9a24a"))
		_box(x0, y0, 7, 1, Color("b07a50"))


## A pair of gloves, fingers up, thumbs out.
func _gloves15(base: Color, lit: Color, dark: Color, cuff: Color, cuff_lit: Color) -> void:
	for side: int in [0, 1]:
		var x0 := 4 + side * 14
		var y0 := 3 + side * 3
		for f in 4:   # the fingers, the middle ones longest
			var top: int = y0 + [3, 0, 0, 2][f]
			_box(x0 + 2 + f * 2, top, 2, 12, base)
			_box(x0 + 2 + f * 2, top, 1, 9, lit if f < 2 else base)
			_box(x0 + 3 + f * 2, top + 1, 1, 8, dark)
		_box(x0 + 2, y0 + 9, 8, 9, base)   # the palm
		_box(x0 + 2, y0 + 10, 2, 7, lit)
		var t := x0 if side == 0 else x0 + 10
		_box(t, y0 + 8, 2, 6, base)   # the thumb
		_box(t, y0 + 13, 2, 2, dark)
		_box(x0 + 1, y0 + 18, 10, 6, cuff)
		_box(x0 + 1, y0 + 18, 10, 1, cuff_lit)


func _hide_gloves() -> void:
	_gloves15(Color("9a7648"), Color("bd9a66"), Color("74552f"), Color("d8c8a4"), Color("f0e4c8"))
	for side: int in [0, 1]:   # the hair at the cuff
		for c in range(5 + side * 14, 15 + side * 14, 2):
			_box(c, 23 + side * 3, 1, 4, Color("b7a47c"))


func _leather_gloves() -> void:
	_gloves15(Color("6b432a"), Color("95623f"), Color("4a2c1a"), Color("56351f"), Color("b07a50"))
	for side: int in [0, 1]:   # a strap at the wrist
		_box(5 + side * 14, 23 + side * 3, 10, 1, Color("c9a24a"))


func _cloth(base: Color, light: Color, dark: Color) -> void:   # a folded length of cloth
	_box(4, 12, 26, 14, base)
	_box(4, 12, 26, 2, light)
	_box(4, 24, 26, 2, dark)
	_box(4, 18, 26, 1, dark)   # the fold
	_box(4, 19, 26, 1, light)
	for x in range(5, 25, 3):   # the weave
		for y in range(14, 24, 2):
			if y != 18:
				_px(x + (y / 2) % 2, y, dark)
	_box(26, 12, 4, 14, base.darkened(0.12))   # the bolt's end
	_box(26, 12, 1, 14, dark)


func _wool_cloth() -> void:
	_cloth(Color("9a4a3a"), Color("c06a52"), Color("6e2e24"))


func _linen() -> void:
	_cloth(Color("e8dfc6"), Color("faf5e6"), Color("bdb196"))


func _flax() -> void:   # a sheaf of stalks, tied, the blue flowers at the top
	for i in 8:
		var x := 9 + i * 2
		_line(x, 31, x + (i - 3.5) * 0.9, 7 + (i * 3) % 4, Color("b0a050") if i % 2 == 0 else Color("cfc070"), 1)
	_box(9, 20, 16, 3, Color("8a5a2b"))
	_box(9, 20, 16, 1, Color("b07a40"))
	for p in [[6, 6], [12, 4], [17, 6], [22, 4], [27, 7], [9, 9], [20, 9]]:
		_ell(p[0], p[1], 1.8, 1.8, Color("6a8ad0"))
		_px(p[0], p[1], Color("c8d8f8"))


func _fescue_seed() -> void:   # 0.68: a nodding head of meadow fescue, straw-green spikelets, and a few loose seeds
	_line(8, 31, 14, 18, Color("7d8a3a"), 1)    # the stem
	_line(14, 18, 20, 7, Color("8f9a44"), 1)
	_line(15, 22, 9, 20, Color("6f8a34"))       # a blade
	for p in [[20, 7, 1], [17, 10, -1], [21, 12, 1], [16, 14, -1], [20, 16, 1], [15, 18, -1]]:
		var x: int = p[0]
		var y: int = p[1]
		var d: int = p[2]
		_line(x - d * 2, y + 1, x + d * 3, y - 2, Color("9aa64a"))   # the spikelet's stalk
		_ell(x + d * 4, y - 2, 1.6, 2.6, Color("8a9a3c"))
		_ell(x + d * 4 - 0.4, y - 2.4, 1.0, 1.8, Color("c8cf78"))
	for p in [[24, 25], [28, 22], [22, 29], [27, 28]]:
		_ell(p[0], p[1], 1.4, 2.4, Color("8c8a3a"))
		_px(p[0], p[1] - 1, Color("d8d48a"))


func _flax_seed() -> void:   # small, glossy, golden-brown
	for p in [[10, 10], [18, 8], [25, 13], [13, 17], [21, 19], [9, 24], [17, 26], [25, 24]]:
		_ell(p[0], p[1], 2.0, 3.0, Color("6a4020"))
		_ell(p[0] - 0.4, p[1] - 0.4, 1.5, 2.4, Color("a8702c"))
		_px(p[0] - 1, p[1] - 1, Color("e8c080"))


func _linen_thread() -> void:   # a skein of pale thread on a wooden spool
	_box(9, 5, 16, 3, Color("8a5a2b"))
	_box(9, 27, 16, 3, Color("8a5a2b"))
	_box(9, 5, 16, 1, Color("b07a40"))
	_box(9, 27, 16, 1, Color("b07a40"))
	_box(11, 8, 12, 19, Color("e8dfc6"))
	for y in range(9, 27, 2):
		_line(11, y, 22, y + 1, Color("c8bc9e"))
	_box(12, 8, 2, 19, Color("faf5e6"))
	_line(23, 20, 30, 26, Color("e8dfc6"))


func _drop_spindle() -> void:   # a shaft, a round whorl low on it, yarn wound above, a hook at the top
	_line(17, 3, 17, 31, Color("8a6238"), 2)
	_line(16, 3, 16, 31, Color("b88a55"), 1)
	_ell(16.5, 25, 8, 3, Color("6e4a28"))   # the whorl
	_ell(16, 24.5, 7, 2.2, Color("a8784a"))
	_ell(16.5, 13, 5, 7, Color("c98a52"))   # the yarn on it
	for y in range(8, 19, 2):
		_line(12, y, 21, y + 1, Color("a86a3c"))
	_line(17, 3, 20, 1, Color("8a6238"))
	_line(20, 1, 21, 3, Color("8a6238"))


# --- 0.54.2: tools in stone and iron: a pole haft, a knapped grey stone or a blue-grey iron head ---

const HAFT := Color("8a6238")
const HAFT_LIT := Color("b88a55")
const STONE := Color("8b877c")
const STONE_LIT := Color("b3ae9f")
const STONE_DARK := Color("625e55")
const IRON := Color("7f8a96")
const IRON_LIT := Color("c3ccd6")
const IRON_DARK := Color("4f5862")
const LASHING := Color("c9a86a")


func _haft(x0: float, y0: float, x1: float, y1: float) -> void:
	_line(x0, y0, x1, y1, HAFT, 2)
	_line(x0 - 1, y0, x1 - 1, y1, HAFT_LIT, 1)


func _stone_axe() -> void:   # a haft rising to the right, a knapped wedge lashed across its head
	_haft(8, 31, 22, 5)
	_ell(23, 9, 6, 4.2, STONE_DARK)
	_ell(22.5, 8.5, 5, 3.4, STONE)
	_ell(21.5, 7.5, 2.4, 1.6, STONE_LIT)
	_line(19, 10, 22, 13, LASHING)
	_line(18, 12, 21, 14, LASHING)


func _stone_pickaxe() -> void:   # a haft, a long pointed stone lashed across it
	_haft(9, 31, 19, 6)
	_line(8, 8, 29, 5, STONE_DARK, 3)
	_line(9, 7, 28, 4, STONE, 2)
	_line(11, 6, 20, 5, STONE_LIT)
	_px(30, 5, STONE_DARK)
	_px(7, 9, STONE_DARK)
	_line(17, 9, 21, 9, LASHING)
	_line(17, 10, 21, 10, LASHING)


func _handaxe() -> void:   # 1.3: a short haft, a bearded iron head for one hand
	_haft(11, 31, 19, 9)
	_poly([Vector2(17, 6), Vector2(27, 4), Vector2(29, 9), Vector2(27, 15), Vector2(22, 12), Vector2(17, 11)], IRON_DARK)
	_poly([Vector2(18, 7), Vector2(26, 5), Vector2(28, 9), Vector2(26, 13), Vector2(22, 11), Vector2(18, 10)], IRON)
	_line(26, 5, 28, 9, IRON_LIT)
	_line(28, 9, 26, 13, IRON_LIT)
	_box(17, 7, 3, 4, IRON_DARK)


func _pickaxe() -> void:   # a haft, a curved iron head with two points
	_haft(10, 31, 18, 7)
	for i in 23:
		var t := float(i) / 22.0
		var x := lerpf(5, 30, t)
		var y := 9.0 - 5.0 * sin(t * PI)
		_line(x, y, x, y + 2.5, IRON_DARK)
		_px(int(x), int(y), IRON)
		_px(int(x), int(y) + 1, IRON)
	for i in 18:
		var t2 := float(i) / 17.0
		_px(int(lerpf(8, 27, t2)), int(8.0 - 4.5 * sin(t2 * PI)), IRON_LIT)
	_box(16, 6, 4, 4, IRON_DARK)


func _stone_hoe() -> void:   # a long haft, a flat stone blade across its end
	_haft(5, 30, 24, 6)
	_ell(26, 12, 4.5, 6, STONE_DARK)
	_ell(25.5, 11.5, 3.6, 5, STONE)
	_ell(24.5, 10, 1.6, 2.4, STONE_LIT)
	_line(22, 7, 25, 6, LASHING)


func _hoe() -> void:   # a long haft, an iron blade bent down from its end
	_haft(5, 30, 23, 6)
	_box(22, 4, 4, 3, IRON_DARK)
	_box(24, 6, 6, 12, IRON_DARK)
	_box(25, 6, 4, 11, IRON)
	_line(25, 7, 25, 16, IRON_LIT)


func _sickle() -> void:   # a short handle, a crescent blade rising from its top and hooking round
	_line(7, 31, 11, 22, HAFT, 3)
	_line(6, 30, 10, 22, HAFT_LIT)
	var c := IRON
	var lit := IRON_LIT
	var dark := IRON_DARK
	for i in 40:
		var t := float(i) / 39.0
		var a := lerpf(PI * 0.78, PI * 2.2, t)
		var r := 10.0
		var w := lerpf(3.5, 1.0, t)
		var x := 18.0 + r * cos(a)
		var y := 13.0 + r * sin(a)
		_line(x, y, 18.0 + (r - w) * cos(a), 13.0 + (r - w) * sin(a), c)
		_px(int(round(x)), int(round(y)), dark)
		_px(int(round(18.0 + (r - w) * cos(a))), int(round(13.0 + (r - w) * sin(a))), lit)


## 0.62.1: the stone sickle is a curved wooden blade with flint teeth set along its inner edge
## (as the old ones were made): it was the iron sickle in grey, the same at a glance.
func _stone_sickle() -> void:
	_line(7, 31, 11, 22, HAFT, 3)
	_line(6, 30, 10, 22, HAFT_LIT)
	for i in 40:
		var t := float(i) / 39.0
		var a := lerpf(PI * 0.78, PI * 2.2, t)
		var w := lerpf(3.5, 1.5, t)
		var x := 18.0 + 10.0 * cos(a)
		var y := 13.0 + 10.0 * sin(a)
		_line(x, y, 18.0 + (10.0 - w) * cos(a), 13.0 + (10.0 - w) * sin(a), Color("8a5a2e"))
		_px(int(round(x)), int(round(y)), Color("5e3b1f"))
	for i in range(2, 38, 4):   # the flints, pale grey, bright edged, toothed inward
		var a2 := lerpf(PI * 0.78, PI * 2.2, float(i) / 39.0)
		var r2 := 10.0 - lerpf(3.5, 1.5, float(i) / 39.0)
		_ell(18.0 + (r2 - 0.5) * cos(a2), 13.0 + (r2 - 0.5) * sin(a2), 1.3, 1.3, STONE_DARK)
		_px(int(round(18.0 + (r2 - 1.5) * cos(a2))), int(round(13.0 + (r2 - 1.5) * sin(a2))), Color("d8d4cc"))
		_px(int(round(18.0 + (r2 - 0.5) * cos(a2))), int(round(13.0 + (r2 - 0.5) * sin(a2))), STONE_LIT)


# --- 0.64: fishing rods: a long pole bowed from the foot-left to the top-right, a pale line down ----

const LINE_THREAD := Color("e8e0c8")


func _rod_pole() -> void:
	for i in 27:   # a pole bending over at its tip
		var t := float(i) / 26.0
		var x := lerpf(3, 27, t)
		var y := lerpf(31, 4, t) + 4.0 * t * t
		_px(int(x), int(y), HAFT)
		_px(int(x) + 1, int(y), HAFT)
		_px(int(x), int(y) - 1, HAFT_LIT)
	_line(3, 31, 7, 27, Color("5e3b1f"), 2)   # the butt, darker, bound
	_line(27, 8, 27, 22, LINE_THREAD)          # the line hangs from the tip


## The stone one: a knapped grey gorge (a stone pointed both ends) tied crosswise on the line, and
## a wooden float above it.
func _stone_rod() -> void:
	_rod_pole()
	_ell(27, 15, 1.6, 2.2, Color("b07a40"))     # the float
	_px(27, 14, Color("d8b080"))
	_line(23, 24, 31, 22, STONE_DARK, 2)        # the gorge
	_line(24, 23, 30, 21, STONE_LIT)
	_px(27, 22, LASHING)


## The iron one: a bright barbed hook curling up from the line's end, a red-topped float, a fish
## coming to it.
func _iron_rod() -> void:
	_rod_pole()
	_ell(27, 13, 1.6, 2.4, Color("e8e0c8"))     # the float, red over white
	_ell(27, 12, 1.6, 1.2, Color("c83c2c"))
	for i in 10:   # the hook: down, round and up to the barb
		var a := lerpf(0.0, PI * 1.15, float(i) / 9.0)
		_px(int(round(25.0 + 2.5 * cos(a))), int(round(23.0 + 2.5 * sin(a))), IRON_DARK)
	_line(27, 22, 27, 24, IRON_LIT)
	_px(22, 22, IRON_LIT)
	_px(21, 21, IRON_LIT)
	_ell(14, 26, 4.5, 2.2, Color("6c8fa8"))     # a fish below, nosing up
	_ell(13.5, 25.5, 3.0, 1.0, Color("a8c4d6"))
	_poly([Vector2(8, 24), Vector2(10, 26), Vector2(8, 28)], Color("6c8fa8"))
	_px(17, 25, LINE)


# --- 0.58: caster weapons and two hands -----------------------------------------------------------

const GLOW := Color("8fd0ff")
const GLOW_LIT := Color("e6f6ff")
const HIDE_WRAP := Color("6e4a2c")


func _staff() -> void:   # a long knotted stave, an iron shoe at its foot, a hide binding and a pale stone set at the head
	_line(9, 31, 23, 4, HAFT, 2)
	_line(8, 31, 22, 4, HAFT_LIT, 1)
	_box(8, 29, 3, 3, IRON_DARK)
	_px(9, 30, IRON_LIT)
	_line(15, 18, 18, 17, HIDE_WRAP, 2)
	_line(14, 20, 17, 19, HIDE_WRAP, 2)
	_ell(24, 4.5, 3.2, 3.2, Color("3a6a8a"))
	_ell(24, 4.5, 2.2, 2.2, GLOW)
	_px(23, 3, GLOW_LIT)


func _idol() -> void:   # a squat stone figure: a head, folded arms, an iron band, a glint for an eye
	_ell(17, 23, 7.5, 8, STONE_DARK)
	_ell(16.5, 22.5, 6.5, 7, STONE)
	_ell(17, 11, 5, 5, STONE_DARK)
	_ell(16.5, 10.5, 4.2, 4.2, STONE)
	_ell(15, 9, 1.6, 1.6, STONE_LIT)
	_line(11, 21, 22, 21, STONE_DARK)
	_box(10, 25, 14, 2, IRON_DARK)
	_line(11, 25, 22, 25, IRON_LIT)
	_px(15, 11, GLOW)
	_px(18, 11, GLOW)


func _pike_haft() -> void:   # one long haft, corner to corner, bound where its two poles meet
	_line(3, 31, 30, 2, HAFT, 2)
	_line(2, 31, 29, 2, HAFT_LIT, 1)
	_line(15, 19, 18, 16, LASHING, 2)


func _pike() -> void:   # the long haft and a narrow iron leaf of a head
	_line(3, 31, 25, 8, HAFT, 2)
	_line(2, 31, 24, 8, HAFT_LIT, 1)
	_line(24, 9, 31, 1, IRON_DARK, 3)
	_line(24, 9, 30, 2, IRON, 2)
	_line(25, 7, 29, 3, IRON_LIT)
	_box(22, 9, 3, 3, IRON_DARK)


func _greatsword() -> void:   # a long blade point up-right, a wide cross-guard, a hide grip and a pommel
	_line(11, 22, 30, 3, IRON_DARK, 3)
	_line(11, 21, 29, 3, IRON, 2)
	_line(13, 19, 28, 4, IRON_LIT)
	_line(6, 17, 15, 26, IRON_DARK, 2)
	_line(5, 29, 10, 23, HIDE_WRAP, 3)
	_ell(4, 30, 2, 2, IRON_DARK)


func _stone_hammer() -> void:   # 0.85: a haft, a rounded stone lashed across its head
	_haft(8, 31, 20, 9)
	_ell(21, 8, 6.5, 4.5, STONE_DARK)
	_ell(20.5, 7.5, 5.5, 3.6, STONE)
	_ell(19, 6.5, 2.4, 1.5, STONE_LIT)
	_line(17, 9, 20, 12, LASHING)
	_line(16, 11, 19, 13, LASHING)


func _hammer() -> void:   # 0.85: a haft, a squared iron head with a flat face and a claw behind
	_haft(8, 31, 19, 10)
	_box(13, 5, 13, 6, IRON_DARK)
	_box(14, 6, 11, 4, IRON)
	_line(14, 6, 24, 6, IRON_LIT)
	_box(25, 4, 3, 8, IRON_DARK)
	_line(13, 5, 10, 3, IRON_DARK, 2)


func _maul() -> void:   # a short haft and a big block of an iron head
	_haft(7, 31, 19, 11)
	_box(14, 3, 14, 10, IRON_DARK)
	_box(15, 4, 12, 8, IRON)
	_line(15, 4, 26, 4, IRON_LIT)
	_line(15, 5, 15, 10, IRON_LIT)


# --- 0.62.1: an icon for every item ------------------------------------------------------------
# Garments by shape first, then colour: a long belted tunic with sleeves, a short quilted vest
# with no sleeves, a pelt of a cloak with a fur collar, a long hooded wool cloak, a short wool
# cape, a long cloak open on its pale lining. Food by how it was kept: smoked hung on a cord in
# its smoke, dried in shrivelled strips. A staff and an idol for each spell: the spell's colour
# and sign. A plan's parchment shows its building; a writing its staff, its idol, its poison.

const PAPER := Color("e8d6a8")
const PAPER_SHADE := Color("c9b07a")
const INK := Color("5a3d22")
const WOOD := Color("8a5a2e")
const WOOD_LIT := Color("b07a40")
const WOOD_DARK := Color("5e3b1f")
const ROCK := Color("8f8f8a")
const ROCK_LIT := Color("bcbcb4")
const ROCK_DARK := Color("5c5c58")
const THATCH := Color("c9a24a")
const THATCH_DARK := Color("9a7a2e")
const WATER := Color("4a8ac0")
const WATER_LIT := Color("9ccaf0")

## Each spell's colour (main, lit, dark), shared by its staff and its idol.
const SPELLS := {
	"firebolt": [Color("e8501c"), Color("ffc840"), Color("9a2a10")],
	"frost_shard": [Color("a8dcf4"), Color("f4fcff"), Color("4f8fbf")],
	"stone_fist": [Color("a89c88"), Color("e0d8c6"), Color("3e3830")],
	"thunderbolt": [Color("f4d22a"), Color("fff6a8"), Color("a08410")],
	"mend": [Color("4cb84a"), Color("b0ee8e"), Color("2a7a2e")],
	"ward": [Color("e4e8f0"), Color("ffffff"), Color("8a94a6")],
	"calm": [Color("b49ae8"), Color("e8dcff"), Color("6e50ac")],
	"hearthglow": [Color("f0a030"), Color("ffe08a"), Color("a8620e")],
}

const PLANS := ["well", "stone_house", "forge", "training_yard", "archery_butts", "loom", "granary",
		"root_cellar", "storehouse", "timber_bridge", "armoury", "smokehouse", "infirmary",
		"stone_bridge", "stone_granary", "stone_storehouse", "watchtower", "workshop",
		"stone_watchtower", "mint", "longship"]   # 0.72; 0.97 the mint; 0.98 the longship


# --- garments ---

func _wool_tunic() -> void:   # long, to the knee, long sleeves, a slit neck and a cord belt: russet wool
	var base := Color("9a4630")
	var lit := Color("c0603e")
	var dark := Color("6a2c1e")
	_line(11, 8, 4, 24, base, 5)    # the sleeves, down to the wrists
	_line(23, 8, 30, 24, base, 5)
	_line(10, 8, 3, 23, lit, 1)
	_box(2, 23, 5, 3, dark)         # the cuffs
	_box(28, 23, 5, 3, dark)
	_poly([Vector2(11, 4), Vector2(23, 4), Vector2(26, 9), Vector2(27, 31), Vector2(7, 31), Vector2(8, 9)], base)
	_box(10, 6, 2, 23, lit)         # lit from the left, the right in shade
	_box(23, 8, 2, 22, dark)
	_ell(17, 4.5, 3.5, 2, dark)     # the neck and its slit
	_box(16, 5, 2, 6, dark)
	_box(8, 18, 19, 2, Color("d9c08a"))   # the cord belt, its ends hanging
	_box(18, 20, 1, 4, Color("d9c08a"))
	_box(20, 20, 1, 3, Color("d9c08a"))
	_box(7, 29, 20, 2, dark)        # the hem


func _quilted_jerkin() -> void:   # short and sleeveless, padded in diamonds, laced up the front: cream linen
	var base := Color("ddd0a8")
	var stitch := Color("a08c5c")
	var dark := Color("8a7448")
	_poly([Vector2(9, 7), Vector2(14, 4), Vector2(20, 4), Vector2(25, 7), Vector2(25, 13), Vector2(27, 27), Vector2(7, 27), Vector2(9, 13)], base)
	_ell(9.5, 8.5, 3, 3, base)      # the padded shoulders
	_ell(24.5, 8.5, 3, 3, base)
	_pattern(base, stitch, func(x, y): return (x + y) % 5 == 0 or (x - y + 40) % 5 == 0)
	_poly([Vector2(13, 4), Vector2(21, 4), Vector2(17, 12)], Color("4a3a24"))   # the neck, open
	_box(16, 12, 2, 15, dark)       # the front edge
	for y in range(13, 26, 3):      # the lacing
		_px(15, y, Color("6b4523"))
		_px(18, y + 1, Color("6b4523"))
		_px(16, y + 1, Color("6b4523"))
		_px(17, y + 2, Color("6b4523"))
	_box(7, 25, 21, 2, dark)        # the bound hem
	_box(7, 9, 1, 14, Color("f2ead2"))


func _hide_cloak() -> void:   # a pelt for a cloak: brown hide, ragged hem, a thick fur collar, a bone toggle
	var hide := Color("8a5a32")
	var lit := Color("a8743f")
	var dark := Color("5e3b1f")
	_poly([Vector2(12, 6), Vector2(22, 6), Vector2(26, 10), Vector2(29, 27), Vector2(31, 31), Vector2(25, 29), Vector2(17, 31), Vector2(9, 29), Vector2(3, 31), Vector2(5, 27), Vector2(8, 10)], hide)
	_poly([Vector2(12, 8), Vector2(16, 8), Vector2(11, 28), Vector2(6, 28)], lit)
	for p in [[22, 15], [24, 21], [12, 22], [20, 25], [26, 26], [14, 16]]:   # the hide's marks
		_ell(p[0], p[1], 1.5, 1, dark)
	_poly([Vector2(17, 11), Vector2(19, 30), Vector2(15, 30)], Color("3a2414"))   # the opening down the front
	_ell(17, 7.5, 10, 3.5, Color("cfc0a0"))   # the fur collar over the shoulders, shaggy below
	for x in range(8, 27):
		var hang := 1 + (x * 5 + 3) % 4
		_box(x, 9, 1, hang + 1, Color("cfc0a0") if x % 2 == 0 else Color("b4a582"))
	for x in range(10, 25, 3):
		_px(x, 7, Color("9a8c70"))
	_ell(14, 6.5, 4, 1.5, Color("ece2c8"))
	_box(16, 10, 3, 2, Color("f0ead8"))    # the bone toggle


func _wool_cloak() -> void:   # long and full, its hood up behind: green wool, a bronze brooch
	var base := Color("4f6f3a")
	var lit := Color("6e9150")
	var dark := Color("34492a")
	_ell(17, 6.5, 6, 5, dark)              # the hood
	_ell(17, 7.5, 3.6, 3.2, Color("1e2a16"))
	_poly([Vector2(12, 8), Vector2(22, 8), Vector2(26, 11), Vector2(31, 32), Vector2(3, 32), Vector2(8, 11)], base)
	_poly([Vector2(11, 10), Vector2(14, 10), Vector2(8, 31), Vector2(5, 31)], lit)
	for f in [[13, 12, 9, 31], [21, 12, 25, 31], [24, 14, 29, 31]]:   # the folds
		_line(f[0], f[1], f[2], f[3], dark)
	_poly([Vector2(17, 12), Vector2(18, 32), Vector2(16, 32)], Color("1e2a16"))   # just parted at the front
	_ell(17, 11, 2, 2, Color("c99a3a"))    # the brooch
	_px(16, 10, Color("f0d080"))


func _wool_cape() -> void:   # short, to the waist: a round cape over the shoulders, a collar, ties: undyed grey wool (1.6: it was blue, and is dyed blue)
	var base := Color("8c8474")
	var lit := Color("aea692")
	var dark := Color("645d50")
	for y in range(9, 27):                 # the lower half of a broad round shape
		for x in S:
			var dx := (x + 0.5 - 17.0) / 15.0
			var dy := (y + 0.5 - 9.0) / 17.0
			if dx * dx + dy * dy <= 1.0:
				_px(x, y, base)
	_pattern(base, lit, func(x, y): return x < 12 and (x - 4) * 2 > (y - 9) * -1 and x + y < 28)
	for x in range(5, 30, 4):              # its folds, and a scalloped hem
		_line(17 + (x - 17) * 0.3, 12, x, 24, dark)
	_ell(17, 9, 7, 3, Color("766e60"))     # the collar
	_ell(17, 8.5, 5, 1.8, lit)
	_ell(17, 8.5, 2.6, 1.2, Color("2c2822"))
	_box(15, 11, 1, 6, Color("e6dcc0"))    # the ties
	_box(19, 11, 1, 5, Color("e6dcc0"))
	_px(15, 17, Color("c9b98f"))
	_px(19, 16, Color("c9b98f"))


func _lined_cloak() -> void:   # long, open at the front and turned back on its cream linen lining, a hide hem: undyed brown wool (1.6: it was red, and is dyed red)
	var base := Color("6b5442")
	var lit := Color("8b7058")
	var dark := Color("463628")
	var lining := Color("ebe2c6")
	var lining_dark := Color("c4b890")
	_poly([Vector2(12, 5), Vector2(22, 5), Vector2(27, 9), Vector2(31, 31), Vector2(3, 31), Vector2(7, 9)], base)
	_poly([Vector2(9, 8), Vector2(12, 8), Vector2(7, 30), Vector2(4, 30)], lit)
	_line(23, 11, 27, 30, dark)
	_poly([Vector2(17, 9), Vector2(24, 31), Vector2(10, 31)], Color("221812"))   # wide open at the front
	_poly([Vector2(16, 9), Vector2(17, 9), Vector2(13, 31), Vector2(9, 31)], lining)   # the lining, turned back each side
	_poly([Vector2(17, 9), Vector2(18, 9), Vector2(25, 31), Vector2(21, 31)], lining_dark)
	_box(3, 29, 29, 2, Color("7a5030"))    # the hide hem
	_box(4, 29, 27, 1, Color("a0703f"))
	_poly([Vector2(11, 4), Vector2(17, 6), Vector2(14, 11)], lining)   # the collar turned down, lined
	_poly([Vector2(23, 4), Vector2(17, 6), Vector2(20, 11)], lining_dark)
	_box(15, 6, 4, 2, Color("b8c0c8"))     # the clasp


# --- food, kept ---

func _dried_meat() -> void:   # three shrivelled strips, dark red-brown, tied with twine
	var tones := [[Color("6e2a1c"), Color("94402a")], [Color("7a321e"), Color("a04a30")], [Color("5e2418"), Color("86382a")]]
	for i in 3:
		var y0 := 9.0 + i * 7.0
		for x in range(4, 31):
			var y := y0 + 1.6 * sin(x * 0.75 + i * 1.3)
			var w := 2.5 + 0.8 * sin(x * 1.9 + i)
			_line(x, y - w * 0.5, x, y + w * 0.5, tones[i][0])
			if x % 3 == i % 3:
				_px(x, int(round(y - w * 0.5)) + 1, tones[i][1])
			if x % 5 == 0:
				_px(x, int(round(y)), Color("4a1a10"))
	_box(14, 6, 2, 22, Color("c9a86a"))   # the twine round them
	_box(14, 6, 1, 22, Color("e0c88a"))


func _smoked_meat() -> void:   # a joint hung on a cord, smoked near black, its bone knob up, a wisp of smoke
	var skin := Color("5a2e18")
	var lit := Color("8a4a26")
	_line(17, 0, 17, 6, Color("c9a86a"))   # the cord
	_ell(17, 21, 9, 10, skin)              # the joint
	_ell(17, 11, 5, 5, skin)
	_ell(14, 18, 4, 6, lit)
	_ell(13, 16, 1.5, 2.5, Color("b06a3a"))
	for y in range(13, 30, 4):             # the netting
		_line(9, y, 25, y + 3, Color("3a1a0c"))
	_ell(17, 6.5, 2.6, 2, Color("eae0c8"))  # the bone's knob
	_box(16, 7, 3, 3, Color("d8ccb0"))
	for i in 10:                           # smoke, curling up on the right
		var t := float(i)
		_px(int(27 + 2 * sin(t * 0.8)), 16 - i, Color("b8b8b4") if i % 2 == 0 else Color("8c8c88"))
		_px(int(28 + 2 * sin(t * 0.8)), 16 - i, Color("d8d8d4"))


func _smoked_fish() -> void:   # two fish hung by the tail from a stick, smoked to bronze, a curl of smoke
	_line(2, 3, 31, 3, WOOD, 2)
	for fx in [10, 23]:
		_poly([Vector2(fx - 3, 4), Vector2(fx + 3, 4), Vector2(fx, 9)], Color("6e4418"))   # the tail
		_ell(fx, 18, 4, 10, Color("8a5a22"))   # the body
		_ell(fx - 1, 17, 2.2, 8, Color("c08a3a"))
		_ell(fx - 1.5, 15, 1, 4, Color("e8bc60"))
		_ell(fx, 27, 3, 3, Color("6e4418"))    # the head, down
		_px(fx + 1, 27, Color("1a1008"))
		for y in range(12, 25, 3):           # the scales
			_px(fx + 1, y, Color("6e4418"))
	for i in 8:                              # smoke between them
		_px(int(16 + 1.5 * sin(i * 0.9)), 16 - i, Color("c8c8c4") if i % 2 == 0 else Color("9a9a96"))


# --- writings ---

func _scribble(x0: int, x1: int, y: int) -> void:   # a line of writing
	for x in range(x0, x1):
		if (x * 7 + y * 3) % 5 != 0:
			_px(x, y, INK)


func _staff_writing() -> void:   # the parchment, a staff drawn across it with its blue stone, writing beside it
	_scroll()
	_line(10, 23, 18, 11, WOOD, 2)
	_ell(19, 10, 2, 2, GLOW)
	_px(18, 9, GLOW_LIT)
	for y in [13, 16, 19, 22]:
		_scribble(20, 25, y)


func _idol_writing() -> void:   # the parchment, a little stone figure drawn on it, writing beside it
	_scroll()
	_ell(13, 19, 3.5, 4, STONE_DARK)
	_ell(13, 19, 2.6, 3, STONE)
	_ell(13, 13, 2.4, 2.4, STONE_DARK)
	_ell(13, 13, 1.6, 1.6, STONE)
	_px(12, 13, GLOW)
	_px(14, 13, GLOW)
	for y in [12, 15, 18, 21]:
		_scribble(19, 25, y)


func _poisoners_notes() -> void:   # loose sheets, not a roll, stained: a green vial drawn on the top one
	_poly([Vector2(5, 9), Vector2(24, 5), Vector2(28, 25), Vector2(9, 29)], PAPER_SHADE)   # the sheet under, askew
	_box(8, 7, 19, 23, PAPER)
	_box(8, 7, 19, 1, Color("f4e8c4"))
	_ell(22, 25, 3, 2, Color("a8b878"))    # the stain
	_box(12, 13, 4, 2, Color("6a5a3a"))    # the vial: a stopper, a neck, a round green belly
	_box(13, 15, 2, 2, Color("6e9a50"))
	_ell(14, 20, 3.5, 3.5, Color("3f7a2e"))
	_ell(13, 19, 1.2, 1.2, Color("a8e070"))
	for y in [11, 14, 17, 20]:
		_scribble(19, 25, y)
	_scribble(10, 24, 25)


# --- the spells: staffs and idols ---

## A spell's sign at (cx, cy), about r across from the centre.
func _sign(spell: String, cx: float, cy: float, r: float) -> void:
	var col: Array = SPELLS[spell]
	var c: Color = col[0]
	var lit: Color = col[1]
	var dark: Color = col[2]
	match spell:
		"firebolt":   # a flame
			_poly([Vector2(cx - r * 0.8, cy + r * 0.3), Vector2(cx - r * 0.5, cy - r * 0.6), Vector2(cx - r * 0.1, cy - r * 0.1), Vector2(cx + r * 0.1, cy - r * 1.2), Vector2(cx + r * 0.5, cy - r * 0.3), Vector2(cx + r * 0.8, cy + r * 0.3)], dark)
			_ell(cx, cy + r * 0.3, r * 0.8, r * 0.7, dark)
			_ell(cx, cy + r * 0.3, r * 0.6, r * 0.55, c)
			_poly([Vector2(cx - r * 0.5, cy + r * 0.2), Vector2(cx, cy - r * 0.8), Vector2(cx + r * 0.5, cy + r * 0.2)], c)
			_ell(cx, cy + r * 0.4, r * 0.3, r * 0.35, lit)
		"frost_shard":   # a long crystal, a shard either side
			_poly([Vector2(cx, cy - r * 1.2), Vector2(cx + r * 0.5, cy), Vector2(cx, cy + r * 1.1), Vector2(cx - r * 0.5, cy)], dark)
			_poly([Vector2(cx, cy - r * 1.0), Vector2(cx + r * 0.35, cy), Vector2(cx, cy + r * 0.9), Vector2(cx - r * 0.35, cy)], c)
			_line(cx - r * 0.1, cy - r * 0.7, cx - r * 0.1, cy + r * 0.5, lit)
			_line(cx - r * 0.5, cy + r * 0.1, cx - r * 1.0, cy - r * 0.4, c)
			_line(cx + r * 0.5, cy + r * 0.1, cx + r * 1.0, cy - r * 0.4, c)
		"stone_fist":   # a fist seen from the front: four fingers curled over, the thumb across them
			_ell(cx, cy, r * 0.95 + 1.0, r * 0.85 + 1.0, dark)
			_ell(cx, cy, r * 0.95, r * 0.85, c)
			_box(int(cx - r * 0.9), int(cy - r * 0.5), int(r * 1.8) + 1, int(r * 1.0), c)
			for k in 3:   # between the fingers
				var kx := int(round(cx - r * 0.45 + k * r * 0.45))
				_box(kx, int(cy - r * 0.8), 1, int(r * 0.7), dark)
			for k in 4:   # the knuckles lit
				_px(int(round(cx - r * 0.7 + k * r * 0.45)), int(cy - r * 0.6), lit)
			_box(int(cx - r * 0.85), int(cy + r * 0.05), int(r * 1.3), 2, lit)   # the thumb
			_box(int(cx - r * 0.85), int(cy + r * 0.05) + 2, int(r * 1.3), 1, dark)
		"thunderbolt":   # a zigzag bolt
			_poly([Vector2(cx + r * 0.3, cy - r * 1.2), Vector2(cx - r * 0.7, cy + r * 0.1), Vector2(cx - r * 0.05, cy + r * 0.1), Vector2(cx - r * 0.4, cy + r * 1.2), Vector2(cx + r * 0.8, cy - r * 0.25), Vector2(cx + r * 0.1, cy - r * 0.25), Vector2(cx + r * 0.6, cy - r * 1.2)], dark)
			_poly([Vector2(cx + r * 0.3, cy - r * 0.95), Vector2(cx - r * 0.45, cy - r * 0.0), Vector2(cx + r * 0.1, cy - r * 0.0), Vector2(cx - r * 0.2, cy + r * 0.9), Vector2(cx + r * 0.55, cy - r * 0.15), Vector2(cx, cy - r * 0.15), Vector2(cx + r * 0.45, cy - r * 0.95)], c)
			_px(int(cx), int(cy - r * 0.5), lit)
		"mend":   # a green sprig: a stem and three leaves
			_line(cx, cy + r, cx, cy - r * 0.2, dark)
			_ell(cx - r * 0.5, cy, r * 0.5, r * 0.3, c)
			_ell(cx + r * 0.5, cy - r * 0.3, r * 0.5, r * 0.3, c)
			_ell(cx, cy - r * 0.75, r * 0.3, r * 0.5, c)
			_px(int(cx - r * 0.6), int(cy - r * 0.1), lit)
			_px(int(cx + r * 0.4), int(cy - r * 0.4), lit)
		"ward":   # a ring about a bright stone
			_ring(cx, cy, r, maxf(1.5, r * 0.35), c)
			_ring(cx, cy, r, 1.0, dark)
			_ell(cx, cy, r * 0.35, r * 0.35, lit)
		"calm":   # a crescent moon
			for y in S:
				for x in S:
					var p := Vector2(x + 0.5, y + 0.5)
					if p.distance_to(Vector2(cx, cy)) <= r and p.distance_to(Vector2(cx + r * 0.55, cy - r * 0.35)) > r * 0.8:
						_px(x, y, c if p.distance_to(Vector2(cx, cy)) < r - 1.0 else dark)
			_px(int(cx - r * 0.55), int(cy), lit)
		"hearthglow":   # a glowing coal and its rays
			for k in 8:
				var a := k * PI / 4.0
				_line(cx + cos(a) * r * 0.6, cy + sin(a) * r * 0.6, cx + cos(a) * r, cy + sin(a) * r, dark)
			_ell(cx, cy, r * 0.6, r * 0.6, c)
			_ell(cx - r * 0.15, cy - r * 0.15, r * 0.3, r * 0.3, lit)


func _staff_of(spell: String) -> void:   # the staff, a band in the spell's colour, the spell's sign for a head
	var col: Array = SPELLS[spell]
	_line(9, 31, 21, 9, HAFT, 2)
	_line(8, 31, 20, 9, HAFT_LIT, 1)
	_box(8, 29, 3, 3, IRON_DARK)
	_px(9, 30, IRON_LIT)
	_line(14, 20, 17, 19, col[2], 2)
	_line(13, 22, 16, 21, col[0], 2)
	_sign(spell, 23.5, 7, 6.0)


func _idol_of(spell: String) -> void:   # the idol, its stone touched with the spell's colour, eyes and band of it, the sign on its belly
	var col: Array = SPELLS[spell]
	var stone := STONE.lerp(col[0], 0.4)
	var stone_dark := STONE_DARK.lerp(col[2], 0.4)
	_ell(17, 23, 7.5, 8, stone_dark)
	_ell(16.5, 22.5, 6.5, 7, stone)
	_ell(17, 11, 5, 5, stone_dark)
	_ell(16.5, 10.5, 4.2, 4.2, stone)
	_ell(15, 9, 1.6, 1.6, STONE_LIT)
	_box(10, 27, 14, 2, col[2])
	_line(11, 27, 22, 27, col[0])
	_px(15, 11, col[1])
	_px(18, 11, col[1])
	_ell(17, 20.5, 6, 6, Color("2b2620"))
	_sign(spell, 17, 20.5, 5.2)


# --- the plans ---

func _blocks(x: int, y: int, w: int, h: int) -> void:   # coursed stone
	_box(x, y, w, h, ROCK)
	for yy in range(y + 2, y + h, 3):
		_box(x, yy, w, 1, ROCK_DARK)
	for yy in range(y, y + h, 3):
		for xx in range(x + ((yy - y) / 3 % 2) * 2, x + w, 4):
			_px(xx, yy, ROCK_DARK)
			_px(xx, yy + 1, ROCK_DARK)
	_box(x, y, w, 1, ROCK_LIT)


func _planks(x: int, y: int, w: int, h: int) -> void:   # boarded timber
	_box(x, y, w, h, WOOD)
	for xx in range(x + 2, x + w, 3):
		_box(xx, y, 1, h, WOOD_DARK)
	_box(x, y, w, 1, WOOD_LIT)


func _roof(x0: int, x1: int, base: int, peak: int, c: Color) -> void:
	_poly([Vector2(x0, base), Vector2((x0 + x1) / 2.0, peak), Vector2(x1, base)], c)


func _plan_of(plan: String) -> void:
	_scroll()
	call("_plan_" + plan)


func _plan_well() -> void:   # a round stone well, a little roof on two posts, a bucket on its rope
	_box(11, 11, 1, 9, WOOD)
	_box(22, 11, 1, 9, WOOD)
	_roof(9, 25, 12, 8, Color("9a4a2a"))
	_line(17, 12, 17, 16, INK)
	_box(16, 16, 3, 2, WOOD_DARK)
	_blocks(10, 18, 14, 6)
	_ell(17, 18.5, 6, 1.2, Color("2a2a30"))


func _plan_stone_house() -> void:   # a stone house: coursed walls, a slate roof, a chimney, a door
	_box(20, 9, 3, 5, ROCK_DARK)
	_roof(8, 26, 15, 8, Color("5a6070"))
	_blocks(10, 15, 14, 9)
	_box(15, 18, 4, 6, WOOD_DARK)
	_box(20, 17, 2, 2, Color("2a2a30"))


func _plan_forge() -> void:   # an anvil, sparks over it
	var iron := Color("4a4a54")
	_poly([Vector2(8, 13), Vector2(12, 12), Vector2(25, 12), Vector2(25, 15), Vector2(12, 15)], iron)
	_box(12, 12, 13, 1, Color("9a9aa8"))
	_box(15, 15, 6, 4, iron)
	_box(12, 19, 12, 4, iron)
	_box(12, 19, 12, 1, Color("6a6a78"))
	for p in [[16, 9], [19, 8], [22, 10], [13, 9], [18, 10]]:
		_px(p[0], p[1], Color("f08a20"))
	_px(19, 9, Color("ffd040"))


func _plan_training_yard() -> void:   # a straw man on a post, arms out, a wooden sword leant by him
	_box(16, 13, 2, 11, WOOD)
	_box(10, 15, 14, 2, WOOD)
	_ell(17, 18, 3.5, 3.5, THATCH)
	_ell(17, 11, 2.6, 2.6, THATCH)
	_px(16, 11, THATCH_DARK)
	_px(18, 11, THATCH_DARK)
	_line(22, 23, 25, 16, WOOD_LIT, 2)
	_box(21, 21, 4, 1, WOOD_DARK)


func _plan_archery_butts() -> void:   # a target, an arrow in it
	_ell(16, 17, 7, 7, THATCH)
	_ell(16, 17, 5, 5, Color("f2ead2"))
	_ell(16, 17, 3, 3, Color("c03a2a"))
	_ell(16, 17, 1.2, 1.2, Color("f2c230"))
	_line(17, 16, 25, 10, WOOD_DARK)
	_box(24, 9, 2, 2, Color("e8e8e8"))


func _plan_loom() -> void:   # a loom's frame, the warp strung down it, cloth woven at its foot
	_box(9, 9, 2, 16, WOOD)
	_box(23, 9, 2, 16, WOOD)
	_box(9, 10, 16, 2, WOOD_LIT)
	for x in range(12, 23, 2):
		_box(x, 12, 1, 7, Color("f2ead2"))
	_box(11, 19, 12, 4, Color("4a6aa0"))
	for x in range(11, 23, 2):
		_px(x, 20, Color("c03a2a"))
		_px(x + 1, 22, Color("c03a2a"))
	_box(9, 23, 16, 2, WOOD)


func _plan_granary() -> void:   # a timber granary up on staddle stones, an ear of grain by it
	_roof(9, 23, 13, 8, THATCH)
	_planks(10, 13, 12, 7)
	_box(15, 14, 3, 5, WOOD_DARK)
	for x in [11, 19]:
		_box(x + 1, 20, 1, 3, ROCK)
		_box(x, 20, 3, 1, ROCK_LIT)
	_box(9, 23, 16, 1, ROCK_DARK)
	for y in range(11, 21, 2):
		_px(24, y, THATCH_DARK)
		_px(25, y + 1, THATCH)


func _plan_root_cellar() -> void:   # a turfed mound, a stone-framed door into it
	_ell(17, 24, 9, 9, Color("6a8a3a"))
	_ell(17, 25, 8, 8, Color("7a5a3a"))
	_box(5, 24, 24, 10, Color(0, 0, 0, 0))   # cut at the ground: the paper's foot below it
	_box(7, 24, 20, 1, PAPER)
	_box(5, 25, 24, 3, PAPER_SHADE)
	_ell(17, 20, 3.5, 4, ROCK)
	_ell(17, 20.5, 2.5, 3, WOOD_DARK)
	_box(13, 21, 9, 3, ROCK)
	_box(15, 21, 5, 3, WOOD_DARK)
	_box(9, 23, 17, 1, Color("4a6a2a"))


func _plan_storehouse() -> void:   # a broad timber store, big braced double doors
	_roof(7, 27, 15, 9, THATCH)
	_planks(9, 15, 16, 9)
	_box(13, 17, 8, 7, WOOD_DARK)
	_line(13, 17, 20, 23, WOOD_LIT)
	_line(20, 17, 13, 23, WOOD_LIT)


func _plan_stone_storehouse() -> void:   # the broad store in coursed stone, a slate roof, braced doors
	_roof(7, 27, 15, 9, Color("5a6070"))
	_blocks(9, 15, 16, 9)
	_box(13, 17, 8, 7, WOOD_DARK)
	_line(13, 17, 20, 23, WOOD_LIT)
	_line(20, 17, 13, 23, WOOD_LIT)


func _plan_timber_bridge() -> void:   # a plank deck on posts over water, a rail
	_box(7, 20, 20, 5, WATER)
	for x in range(8, 26, 4):
		_px(x, 21, WATER_LIT)
		_px(x + 2, 23, WATER_LIT)
	for x in [10, 17, 23]:
		_box(x, 16, 2, 8, WOOD_DARK)
	_box(7, 15, 20, 3, WOOD)
	_box(7, 15, 20, 1, WOOD_LIT)
	_box(7, 11, 20, 1, WOOD)
	for x in [8, 13, 18, 23]:
		_box(x, 11, 1, 4, WOOD)


func _plan_stone_bridge() -> void:   # a stone arch over water
	_box(7, 20, 20, 5, WATER)
	for x in range(8, 26, 4):
		_px(x, 23, WATER_LIT)
	_blocks(7, 12, 20, 10)
	for y in range(15, 23):   # the arch: the water under it
		for x in range(7, 27):
			var dx := (x + 0.5 - 17.0) / 6.0
			var dy := (y + 0.5 - 22.0) / 6.5
			if dx * dx + dy * dy <= 1.0:
				_px(x, y, WATER if y >= 20 else Color("2e5a80"))


func _plan_armoury() -> void:   # a shield, a sword upright behind it
	_box(16, 8, 2, 16, IRON)
	_box(16, 8, 1, 16, IRON_LIT)
	_box(13, 11, 8, 2, Color("8a6a3a"))
	_poly([Vector2(10, 13), Vector2(24, 13), Vector2(24, 18), Vector2(17, 25), Vector2(10, 18)], IRON_DARK)
	_poly([Vector2(11, 14), Vector2(23, 14), Vector2(23, 18), Vector2(17, 23.5), Vector2(11, 18)], Color("3a5a9a"))
	_ell(17, 17.5, 1.6, 1.6, IRON_LIT)


func _plan_smokehouse() -> void:   # a little hut with smoke pouring from its roof, a fish hung outside
	_roof(10, 22, 17, 12, Color("9a4a2a"))
	_planks(11, 17, 10, 7)
	_box(15, 19, 3, 5, WOOD_DARK)
	_box(18, 10, 2, 4, ROCK_DARK)
	_ell(20, 8, 2.2, 1.6, Color("9a9a96"))
	_ell(23, 10, 2.2, 1.8, Color("b4b4b0"))
	_ell(25, 7.5, 1.6, 1.4, Color("c8c8c4"))
	_box(23, 15, 1, 2, INK)
	_ell(23.5, 20, 1.6, 3, Color("a8702c"))


func _plan_infirmary() -> void:   # a bed, its blanket and pillow, a green cross over it
	_box(8, 18, 2, 6, WOOD)
	_box(24, 20, 2, 4, WOOD)
	_box(8, 20, 18, 2, WOOD_LIT)
	_box(10, 17, 4, 3, Color("fbf7ec"))
	_box(14, 17, 12, 3, Color("4a8a5a"))
	_box(16, 8, 3, 8, Color("3f9a3a"))
	_box(13, 10, 9, 3, Color("3f9a3a"))


func _plan_watchtower() -> void:   # tall legs splayed, a platform, a little roofed lookout
	_line(12, 24, 15, 13, WOOD, 2)
	_line(22, 24, 19, 13, WOOD, 2)
	_line(13, 22, 21, 16, WOOD_DARK)
	_line(21, 22, 13, 16, WOOD_DARK)
	_box(12, 12, 11, 2, WOOD_LIT)
	_box(13, 9, 9, 3, WOOD)
	_roof(11, 24, 10, 5, Color("9a4a2a"))
	_px(16, 10, INK)
	_px(18, 10, INK)


func _written_plan_stone_watchtower() -> void:   # (for `--only written_plan_stone_watchtower`)
	_plan_of("stone_watchtower")


func _plan_stone_watchtower() -> void:   # 0.72: a round tower of grey blocks, a slit, a slate cap
	_blocks(12, 11, 10, 14)
	for y in range(11, 25):   # rounded: shade its sides
		_px(12, y, ROCK_DARK)
		_px(21, y, ROCK_DARK)
	_box(16, 14, 1, 3, INK)   # an arrow slit
	_box(15, 20, 3, 5, WOOD_DARK)   # the door
	_box(11, 9, 12, 2, ROCK_DARK)   # the parapet
	_roof(11, 24, 8, 4, Color("5f6a75"))


func _plan_workshop() -> void:   # a saw and a hammer, crossed
	_poly([Vector2(9, 21), Vector2(21, 9), Vector2(24, 12), Vector2(12, 24)], IRON)   # the saw's blade
	for i in 7:
		_px(10 + i * 2, 23 - i * 2, IRON_DARK)
	_box(21, 7, 4, 4, WOOD)
	_line(11, 9, 22, 22, WOOD, 2)   # the hammer's haft
	_box(8, 8, 6, 3, IRON_DARK)
	_px(9, 8, IRON_LIT)


func _plan_stone_granary() -> void:   # a round stone granary, a conical thatch, an ear of grain by it
	_blocks(10, 13, 12, 11)
	for y in range(13, 24):   # rounded: shade its sides
		_px(10, y, ROCK_DARK)
		_px(21, y, ROCK_DARK)
	_roof(8, 24, 14, 7, THATCH)
	_box(14, 18, 4, 6, WOOD_DARK)
	for y in range(11, 21, 2):
		_px(24, y, THATCH_DARK)
		_px(25, y + 1, THATCH)


func _dried_fish() -> void:   # two fish split, flattened and dried stiff, pale, crossed and tied: stockfish
	for side: int in [0, 1]:
		var a := Vector2(5, 29) if side == 0 else Vector2(29, 29)
		var b := Vector2(24, 9) if side == 0 else Vector2(10, 9)
		var d := (b - a).normalized()
		var n := Vector2(-d.y, d.x)
		var body := Color("cbbd96") if side == 0 else Color("bfb08a")
		var pts := []
		for k in 9:   # blunt at the head, wide, narrowing to the tail
			var t := float(k) / 8.0
			pts.append(a + (b - a) * t + n * (3.8 * sin(PI * (0.15 + 0.75 * t))))
		for k in range(8, -1, -1):
			var t := float(k) / 8.0
			pts.append(a + (b - a) * t - n * (3.8 * sin(PI * (0.15 + 0.75 * t))))
		_poly(pts, body)
		_line(a.x + d.x * 3, a.y + d.y * 3, b.x - d.x * 3, b.y - d.y * 3, Color("e6dcc0"))   # the split flesh, pale down the middle
		_poly([b - d, b + d * 4 + n * 3.5, b + d * 2.5, b + d * 4 - n * 3.5], Color("9a8a64"))   # the tail
		_px(int(a.x + d.x * 2 + n.x * 1.5), int(a.y + d.y * 2 + n.y * 1.5), Color("3a3020"))   # the eye
	_box(15, 15, 4, 4, Color("8a6a3a"))   # the twine where they cross
	_box(15, 16, 4, 1, Color("c9a86a"))


func _egg_posset() -> void:   # a wooden tankard of egg posset, its gold froth heaped over the rim, steaming
	var wood := Color("8a5a2e")
	_ring(26, 20, 5, 2, Color("6b4523"))         # the handle
	_box(9, 13, 15, 17, wood)                    # the tankard, staved
	for x in range(11, 23, 3):
		_box(x, 14, 1, 16, Color("6e4626"))
	_box(10, 13, 2, 16, Color("b07a40"))
	_box(9, 16, 15, 2, IRON_DARK)                # two hoops
	_box(9, 26, 15, 2, IRON_DARK)
	_ell(16.5, 12.5, 8.5, 3.6, Color("d8a850"))  # the froth heaped up
	_ell(16, 11.5, 7, 2.8, Color("f2d27a"))
	_ell(14, 10.8, 2.8, 1.1, Color("fff0c0"))
	_px(10, 15, Color("c4707a"))                 # a drip of the berry water
	_px(10, 16, Color("c4707a"))
	for i in 6:                                  # steam
		_px(int(13 + 1.5 * sin(i * 0.9)), 7 - i, Color("d8d8d4"))
		_px(int(20 + 1.5 * sin(i * 0.9 + 2.0)), 7 - i, Color("c0c0bc"))


# --- 0.68: hemp, paper and ink, a written plan -------------------------------------------------

func _hemp_seed() -> void:   # round grey-green seeds, mottled
	for p in [[10, 11], [18, 8], [25, 13], [13, 18], [21, 19], [9, 25], [17, 26], [25, 24]]:
		_ell(p[0], p[1], 2.6, 2.4, Color("4e5a3a"))
		_ell(p[0] - 0.3, p[1] - 0.3, 2.0, 1.8, Color("8a9468"))
		_px(p[0] - 1, p[1] - 1, Color("c8d0a0"))


func _hemp_stalks() -> void:   # a sheaf of tall green stalks, tied, the narrow leaves at the top
	for i in 7:
		var x := 9 + i * 2.5
		_line(x, 31, x + (i - 3) * 0.6, 6 + (i * 5) % 3, Color("5f7d34") if i % 2 == 0 else Color("7f9c44"), 1)
	_box(9, 21, 17, 3, Color("8a5a2b"))
	_box(9, 21, 17, 1, Color("b07a40"))
	for p in [[8, 6], [14, 3], [20, 5], [26, 4], [11, 10], [23, 9]]:
		_line(p[0] - 2, p[1] + 2, p[0] + 2, p[1] - 2, Color("4f7a2a"), 1)
		_line(p[0] + 2, p[1] + 2, p[0] - 2, p[1] - 2, Color("6a9a36"), 1)


func _retted_hemp() -> void:   # the stalks soaked grey-brown, limp, the fibre loosening
	for i in 7:
		var x := 9 + i * 2.5
		_line(x, 30, x + (i - 3) * 1.4, 8 + (i * 5) % 4, Color("8a7a58") if i % 2 == 0 else Color("a89a74"), 1)
	_box(9, 20, 17, 3, Color("6e5a3a"))
	for i in 4:
		_line(10 + i * 4, 8, 12 + i * 4, 13, Color("d8ccaa"))


func _hemp_pulp() -> void:   # a wooden bowl of pale wet mash
	_ell(17, 21, 12, 7, WOOD_DARK)
	_ell(17, 20, 11, 6, WOOD)
	_ell(17, 17, 10, 3.5, Color("d8d0b8"))
	for p in [[12, 16], [19, 17], [23, 16], [15, 18]]:
		_px(p[0], p[1], Color("f4eedc"))
		_px(p[0] + 1, p[1], Color("b8ae94"))


func _hemp_fibre() -> void:   # a combed hank of long pale-gold fibre, tied at the top
	for i in 9:
		_line(13 + i, 7, 9 + i * 2, 30, Color("c8b078") if i % 2 == 0 else Color("e0cc94"), 1)
	_box(12, 6, 11, 3, Color("8a5a2b"))


func _paper() -> void:   # a few sheets, one over another, the deckle edge rough
	_box(9, 8, 17, 21, PAPER_SHADE)
	_box(7, 6, 17, 21, Color("efe4c4"))
	for x in range(7, 24, 2):
		_px(x, 6, PAPER_SHADE)
		_px(x + 1, 26, PAPER_SHADE)


func _ink() -> void:   # a squat clay pot, dark ink inside, a quill in it
	_ell(16, 23, 9, 7, Color("6a4a32"))
	_ell(16, 22, 8, 6, Color("9a6a44"))
	_ell(16, 17, 6, 2, Color("2a1a2a"))
	_line(17, 17, 26, 3, Color("e8e4d8"), 2)
	_line(18, 15, 25, 5, Color("b8b0a0"), 1)


func _paper_frame() -> void:   # a square wooden frame, a screen of reeds across it
	_box(6, 6, 22, 22, WOOD)
	_box(9, 9, 16, 16, Color("c8b878"))
	for x in range(9, 25, 2):
		_line(x, 9, x, 24, Color("a89858"))
	_box(6, 6, 22, 1, WOOD_LIT)
	_box(6, 6, 1, 22, WOOD_LIT)


func _rope() -> void:   # a coil of twisted rope, its end hanging
	_ring(16, 16, 11, 4, Color("a8844c"))
	_ring(16, 16, 6, 3, Color("8a6a38"))
	for a in 12:
		var t := a * TAU / 12.0
		_px(int(16 + cos(t) * 9), int(16 + sin(t) * 9), Color("d8b878"))
	_line(26, 18, 30, 30, Color("a8844c"), 2)


func _written_plan() -> void:   # the parchment, lines of ink and a drawing in the corner: any plan
	_scroll()
	for y in [11, 14, 17]:
		_line(9, y, 19, y, INK)
	_box(20, 11, 5, 5, Color("8a6a48"))
	_line(9, 21, 24, 21, INK)
	_line(9, 23, 17, 23, INK)

# --- 0.68: coin pouches (systems/pouch.gd) ---------------------------------------------------

const COIN := Color("d9a441")
const COIN_LIT := Color("f4d27a")
const COIN_DARK := Color("9a6a22")


func _coin_at(cx: float, cy: float) -> void:
	_ell(cx, cy, 3.2, 2.2, COIN_DARK)
	_ell(cx - 0.3, cy - 0.3, 2.6, 1.7, COIN)
	_px(int(cx) - 1, int(cy) - 1, COIN_LIT)


## A drawstring bag of pale linen: a round belly, the neck gathered tight, the string's ends and a
## loop hanging; two coins at its foot.
func _linen_pouch() -> void:
	var base := Color("e4d9bc")
	var light := Color("f7f1df")
	var dark := Color("b3a682")
	_ell(17, 22, 10, 9, dark)
	_ell(16.5, 21.5, 9, 8, base)
	_ell(14, 19, 4, 4, light)
	_poly([Vector2(12, 14), Vector2(22, 14), Vector2(19.5, 10), Vector2(14.5, 10)], base)   # the gathered neck
	for x in [14, 16, 18, 20]:   # its folds
		_line(x, 10, x + (x - 17) * 0.3, 14, dark)
	_box(13, 9, 9, 2, Color("8a6a3a"))   # the drawstring, tied
	_line(21, 10, 26, 15, Color("8a6a3a"))
	_line(21, 10, 27, 12, Color("8a6a3a"))
	_ring(10, 7, 3.2, 1.2, Color("8a6a3a"))   # the loop for the belt
	_coin_at(26, 28)
	_coin_at(22, 30)


## A purse cut from a hide: a squared brown body, a rounded flap over its mouth with a thong
## through it, stitching along the edge, a coin at the side.
func _hide_purse() -> void:
	var base := Color("8a5a32")
	var light := Color("b07a48")
	var dark := Color("5e3a1e")
	_box(7, 12, 20, 17, dark)
	_box(8, 13, 18, 15, base)
	_box(9, 14, 6, 6, light)
	for x in range(9, 26, 2):   # the stitching along the foot
		_px(x, 26, Color("d8c090"))
	_poly([Vector2(7, 12), Vector2(27, 12), Vector2(25, 20), Vector2(17, 23), Vector2(9, 20)], dark)   # the flap
	_poly([Vector2(8, 13), Vector2(26, 13), Vector2(24, 19), Vector2(17, 21.5), Vector2(10, 19)], Color("744a28"))
	_line(17, 20, 17, 27, Color("3e2612"), 2)   # the thong, tied
	_line(17, 27, 14, 31, Color("3e2612"))
	_line(17, 27, 20, 31, Color("3e2612"))
	_line(10, 12, 13, 6, Color("3e2612"))   # the strap
	_line(24, 12, 21, 6, Color("3e2612"))
	_line(13, 6, 21, 6, Color("3e2612"))
	_coin_at(29, 26)


## A stiff dark purse on an iron frame: the bar across its top with a twist clasp, iron corners
## and rivets, a coin beside it.
func _iron_bound_purse() -> void:
	var base := Color("5a3a24")
	var light := Color("7e5434")
	var dark := Color("3a2414")
	_ell(17, 21, 12, 10, dark)
	_ell(17, 20.5, 11, 9, base)
	_ell(13, 18, 4, 4, light)
	_box(5, 11, 24, 4, IRON_DARK)   # the frame
	_box(5, 11, 24, 2, IRON)
	_box(6, 11, 22, 1, IRON_LIT)
	_ell(14, 9, 2, 2, IRON)   # the twist clasp, two knobs
	_ell(20, 9, 2, 2, IRON)
	_px(14, 8, IRON_LIT)
	_px(20, 8, IRON_LIT)
	for p in [[7, 13], [27, 13], [10, 27], [24, 27]]:   # rivets
		_px(p[0], p[1], IRON_LIT)
	_box(7, 25, 3, 4, IRON_DARK)   # iron at the corners
	_box(24, 25, 3, 4, IRON_DARK)
	_coin_at(29, 29)


# --- 0.69.1 -------------------------------------------------------------------------------------

func _tower_shield() -> void:   # a tall board of planks, bound with iron at top and foot, a boss
	_box(9, 3, 16, 28, WOOD_DARK)
	_box(10, 4, 14, 26, WOOD)
	for x in [13, 17, 21]:
		_line(x, 4, x, 29, WOOD_DARK)
	_box(10, 4, 1, 26, WOOD_LIT)
	_box(9, 6, 16, 2, IRON_DARK)
	_box(9, 26, 16, 2, IRON_DARK)
	_box(10, 6, 14, 1, IRON_LIT)
	_ell(17, 17, 3.2, 3.2, IRON_DARK)
	_ell(16.5, 16.5, 2.2, 2.2, IRON)
	_px(16, 16, IRON_LIT)


func _spell_scroll() -> void:   # a scroll tied with a violet cord, a glowing sign on it
	_box(6, 9, 22, 16, PAPER)
	_ell(6, 17, 2.5, 8.5, PAPER_SHADE)
	_ell(28, 17, 2.5, 8.5, PAPER_SHADE)
	_line(10, 12, 16, 12, INK)
	_line(10, 21, 15, 21, INK)
	_line(19, 21, 24, 21, INK)
	_ell(20.5, 14.5, 3.5, 3.5, Color("6e50ac"))
	_ell(20.5, 14.5, 2.2, 2.2, Color("e8dcff"))
	_box(4, 16, 26, 2, Color("8a5ac0"))


func _written_map() -> void:   # 0.76: a sheet of paper, a river and hills inked on it, a red cross
	_box(5, 7, 24, 20, PAPER)
	_box(5, 7, 24, 2, PAPER_SHADE)
	_box(5, 25, 24, 2, PAPER_SHADE)
	for p in [[8, 12, 12, 16], [12, 16, 17, 15], [17, 15, 20, 20], [20, 20, 26, 22]]:   # a river
		_line(p[0], p[1], p[2], p[3], Color("4a78a8"))
	for x in [9, 14]:   # hills
		_line(x, 22, x + 2, 19, INK)
		_line(x + 2, 19, x + 4, 22, INK)
	_line(22, 10, 25, 13, Color("b0222e"))   # the cross
	_line(25, 10, 22, 13, Color("b0222e"))


# --- 0.70: cows and pigs --------------------------------------------------------------------

func _salt() -> void:   # 0.77: a heap of grey-white salt crust in a shallow wooden bowl
	_ell(17, 25, 13, 4.5, Color("70492a"))
	_ell(17, 23.5, 12, 3.8, Color("9a6b3d"))
	_poly([Vector2(7, 23), Vector2(11, 15), Vector2(15, 11), Vector2(19, 10), Vector2(23, 13), Vector2(27, 22)], Color("d7d6cf"))
	_poly([Vector2(11, 15), Vector2(15, 11), Vector2(19, 10), Vector2(17, 15)], Color("f2f1ea"))
	for p in [[10, 21], [14, 18], [20, 19], [23, 21], [17, 22], [13, 22]]:   # the crystals' grit
		_px(p[0], p[1], Color("a8a79e"))
	_px(16, 12, Color("ffffff"))
	_px(21, 14, Color("ffffff"))


func _silver_ore() -> void:   # 0.97: a lump of grey rock seamed and flecked with silver
	_poly([Vector2(5, 22), Vector2(8, 13), Vector2(15, 8), Vector2(24, 9), Vector2(29, 16), Vector2(28, 25), Vector2(19, 28), Vector2(9, 27)], Color("6e6a66"))
	_poly([Vector2(8, 13), Vector2(15, 8), Vector2(24, 9), Vector2(20, 14), Vector2(12, 16)], Color("8e8a85"))
	_line(9, 22, 16, 17, Color("c9d2da"), 2)
	_line(16, 17, 25, 19, Color("c9d2da"))
	_line(13, 25, 21, 23, Color("aab4bc"))
	for p in [[11, 20], [18, 18], [23, 18], [15, 24], [20, 13]]:
		_px(p[0], p[1], Color("ffffff"))
	for p in [[24, 24], [10, 16], [26, 14]]:
		_px(p[0], p[1], Color("4a4642"))


func _silver_ingot() -> void:   # 0.97: a bar of silver, bright on top, a stamped mark
	_poly([Vector2(4, 22), Vector2(9, 14), Vector2(29, 14), Vector2(30, 22)], Color("d8e0e6"))
	_poly([Vector2(4, 22), Vector2(30, 22), Vector2(28, 27), Vector2(6, 27)], Color("8a949c"))
	_box(28, 15, 2, 7, Color("aab4bc"))
	_ell(19, 18, 3, 1.8, Color("aab4bc"))
	_px(19, 18, Color("6c7680"))
	_line(10, 15, 18, 15, Color("ffffff"))
	_px(25, 16, Color("ffffff"))


func _coin_die() -> void:   # 0.97: an iron punch, its face cut with a coin's mark, and a struck coin by it
	_box(13, 4, 8, 18, Color("4a4e54"))
	_box(13, 4, 3, 18, Color("6a7078"))
	_box(12, 3, 10, 2, Color("8a9096"))
	_box(12, 21, 10, 3, Color("3a3e44"))
	_line(15, 22, 19, 22, Color("9aa0a6"))
	_ell(22, 27, 6, 3.2, Color("aab4bc"))
	_ell(22, 26.5, 5, 2.4, Color("d8e0e6"))
	_ell(22, 26.5, 2, 1, Color("8a949c"))
	_px(20, 25, Color("ffffff"))


func _plan_mint() -> void:   # 0.97: a coin, its mark, on the parchment, a hammer by it
	_ell(15, 17, 7, 7, INK)
	_ell(15, 17, 5.8, 5.8, Color("c9d2da"))
	_ell(15, 17, 3, 3, Color("8a949c"))
	_px(15, 17, INK)
	_line(21, 22, 26, 13, WOOD, 2)
	_box(23, 10, 6, 3, Color("4a4a54"))


func _plan_longship() -> void:   # 0.98: a longship side on, on the parchment: curled prow and stern, shields, a striped sail
	var hull := Color("6a4426")
	_poly([Vector2(7, 21), Vector2(27, 21), Vector2(24, 25), Vector2(10, 25)], hull)
	_line(7, 21, 5, 16, hull, 2)
	_line(27, 21, 29, 16, hull, 2)
	_px(4, 15, hull)
	_px(30, 15, hull)
	for x in [10, 14, 18, 22]:
		_px(x, 22, Color("b8322a"))
		_px(x + 1, 22, Color("d8b040"))
	_line(17, 8, 17, 21, WOOD_DARK)
	_box(12, 9, 11, 8, Color("e8dcc0"))
	for y in [10, 13, 16]:
		_box(12, y, 11, 1, Color("b8322a"))
	_line(11, 9, 23, 9, WOOD_DARK)


func _butter() -> void:   # a pat of butter on a wooden board, a knife's mark in it
	_poly([Vector2(3, 24), Vector2(28, 24), Vector2(31, 28), Vector2(6, 28)], Color("9a6b3d"))
	_box(6, 28, 25, 1, Color("70492a"))
	_poly([Vector2(8, 14), Vector2(24, 14), Vector2(27, 17), Vector2(27, 24), Vector2(10, 24), Vector2(8, 21)], Color("f2d67a"))
	_poly([Vector2(8, 14), Vector2(24, 14), Vector2(27, 17), Vector2(11, 17)], Color("fae6a0"))
	_box(25, 17, 2, 7, Color("d9b450"))
	_line(13, 19, 20, 19, Color("d9b450"))
	_px(11, 15, Color("fffbe6"))


func _cheese() -> void:   # a round of cheese, a wedge cut out, the pale paste and its eyes
	_ell(17, 20, 13, 8, Color("c8902e"))      # the rind
	_ell(17, 18, 13, 7, Color("e8c060"))
	_ell(17, 16, 12, 5.5, Color("f2d27a"))    # the top
	for y in range(13, 25):                    # the cut face, where the wedge was taken
		for x in range(17, 31):
			if Geometry2D.is_point_in_polygon(Vector2(x + 0.5, y + 0.5), PackedVector2Array([Vector2(17, 16), Vector2(29, 13.5), Vector2(29, 23), Vector2(17, 21)])):
				img.set_pixel(x, y, Color("f6e2a0"))
	for p in [[22, 18], [26, 17], [24, 21]]:
		_px(p[0], p[1], Color("d9b460"))
	_ell(10, 15, 3, 1.2, Color("fbe8a8"))


func _leather() -> void:   # a squared piece of tanned leather, a corner turned up, a stitched edge
	_poly([Vector2(4, 9), Vector2(27, 6), Vector2(30, 26), Vector2(6, 29)], Color("8a5a2e"))
	_poly([Vector2(6, 11), Vector2(25, 8.5), Vector2(27, 15), Vector2(8, 17)], Color("a06a38"))
	_poly([Vector2(22, 29), Vector2(30, 26), Vector2(29, 19)], Color("c48a52"))   # the corner turned up, its flesh side
	for i in range(0, 11):   # the stitching along the top edge
		_px(6 + i * 2, 10 - i / 4, Color("e0c890"))
	for p in [[12, 21], [18, 23], [15, 13]]:
		_px(p[0], p[1], Color("6a4220"))


func _leather_jerkin() -> void:   # a sleeveless jerkin of tanned leather, laced at the front, studded at the shoulders
	var base := Color("8a5a2e")
	var dark := Color("5e3b1f")
	_poly([Vector2(9, 7), Vector2(14, 4), Vector2(20, 4), Vector2(25, 7), Vector2(25, 13), Vector2(26, 28), Vector2(8, 28), Vector2(9, 13)], base)
	_ell(9.5, 8.5, 3, 3, base)
	_ell(24.5, 8.5, 3, 3, base)
	_box(10, 8, 2, 18, Color("b07a44"))
	_poly([Vector2(13, 4), Vector2(21, 4), Vector2(17, 12)], Color("3a2414"))
	_box(16, 12, 2, 16, dark)
	for y in range(13, 27, 3):
		_px(15, y, Color("d9c08a"))
		_px(18, y + 1, Color("d9c08a"))
	for p in [[9, 8], [11, 7], [23, 7], [25, 8]]:
		_px(p[0], p[1], Color("c8c8c0"))
	_box(8, 26, 19, 2, dark)



func _studded_jerkin() -> void:   # 0.88: the leather jerkin darker, riveted all over with iron studs in rows
	var base := Color("6a4426")
	var dark := Color("432a16")
	_poly([Vector2(9, 7), Vector2(14, 4), Vector2(20, 4), Vector2(25, 7), Vector2(25, 13), Vector2(26, 28), Vector2(8, 28), Vector2(9, 13)], base)
	_ell(9.5, 8.5, 3, 3, base)
	_ell(24.5, 8.5, 3, 3, base)
	_poly([Vector2(13, 4), Vector2(21, 4), Vector2(17, 12)], Color("2a180c"))
	_box(16, 12, 2, 16, dark)
	for y in range(9, 27, 3):   # rows of studs either side of the lacing, staggered
		for x in range(10 + (y / 3) % 2, 16, 3):
			_px(x, y, Color("c8ccd0"))
			_px(x, y + 1, Color("6a7078"))
		for x in range(19 + (y / 3) % 2, 25, 3):
			_px(x, y, Color("c8ccd0"))
			_px(x, y + 1, Color("6a7078"))
	for p in [[9, 8], [11, 7], [23, 7], [25, 8]]:
		_px(p[0], p[1], Color("e0e4e8"))
	_box(8, 26, 19, 2, Color("8a9098"))

# --- 0.70: the new crops ------------------------------------------------------------------------

func _seeds(pts: Array, c: Color, rx := 2.2, ry := 3.2) -> void:
	for p in pts:
		_ell(p[0], p[1], rx, ry, c.darkened(0.3))
		_ell(p[0] - 0.4, p[1] - 0.4, rx - 0.6, ry - 0.6, c)
		_px(int(p[0]) - 1, int(p[1]) - 1, c.lightened(0.4))


func _oats_seed() -> void:   # long pale husked grains
	for p in [[9, 10], [18, 8], [26, 13], [13, 19], [22, 21], [10, 27], [20, 28]]:
		_ell(p[0], p[1], 1.8, 4.0, Color("a89a68"))
		_ell(p[0] - 0.3, p[1] - 0.5, 1.2, 3.2, Color("d8cc98"))


func _oats() -> void:   # a stalk with nodding, dangling spikelets
	_line(16, 32, 17, 4, Color("b8a850"), 2)
	_line(16, 26, 9, 20, Color("8a9a40"))
	for i in 5:
		var y := 7 + i * 4
		var side := 1 if i % 2 == 0 else -1
		_line(17, y, 17 + side * 6, y + 3, Color("c8b868"))
		_ell(17 + side * 7, y + 5, 1.6, 2.8, Color("e4d48c"))
		_px(17 + side * 7, y + 4, Color("f8eebc"))


func _rye_seed() -> void:   # slender grey-green grains
	_seeds([[9, 10], [17, 8], [25, 12], [12, 19], [21, 20], [9, 27], [19, 28], [27, 25]], Color("8a8a5a"), 1.6, 3.4)


func _rye() -> void:   # a tall thin ear, long awns, a blue-grey cast
	_line(8, 32, 15, 14, Color("a09048"), 2)
	_line(11, 28, 4, 23, Color("7a8a50"))
	var c := Color("a8a878")
	for i in 6:
		var t := i / 5.0
		var x := lerpf(15, 23, t)
		var y := lerpf(13, 3, t)
		_grain(x - 2.2, y + 1, c)
		_grain(x + 2.0, y - 0.6, c.lightened(0.1))
	for i in 6:
		var t := i / 5.0
		_line(lerpf(15, 23, t) + 1, lerpf(13, 3, t) - 2, lerpf(15, 23, t) + 9, lerpf(13, 3, t) - 6, Color("dcd8b0"))


func _rice_seed() -> void:   # small white grains
	_seeds([[10, 10], [17, 7], [24, 11], [13, 17], [21, 18], [9, 24], [17, 26], [25, 24], [28, 17]], Color("ece6d2"), 1.8, 2.8)


func _rice() -> void:   # a bowl heaped with white rice
	_ell(17, 21, 13, 9, Color("7a4a2a"))
	_box(3, 12, 28, 9, Color(0, 0, 0, 0))
	_ell(17, 21, 13, 3.6, Color("9a6438"))
	_ell(17, 18, 10, 6, Color("f4f0e4"))
	_box(6, 19, 22, 2, Color("f4f0e4"))
	for p in [[12, 15], [16, 13], [20, 15], [14, 18], [19, 18], [23, 18]]:
		_px(p[0], p[1], Color("c8c2ae"))
	_box(9, 28, 16, 2, Color("54341a"))


func _cabbage_seed() -> void:   # tiny round dark seeds
	_seeds([[10, 10], [18, 8], [25, 13], [13, 17], [21, 19], [9, 24], [17, 26], [25, 24]], Color("5a3a2a"), 2.0, 2.0)


func _cabbage() -> void:   # a round head, its outer leaves spread
	_ell(17, 19, 14, 11, Color("4a8a3a"))
	_ell(17, 18, 10, 9, Color("78b85a"))
	_ell(17, 17, 7, 6, Color("a4d880"))
	_line(17, 11, 17, 26, Color("5a9a48"))
	_line(11, 14, 15, 22, Color("5a9a48"))
	_line(23, 14, 19, 22, Color("5a9a48"))
	_px(15, 14, Color("d8f4b8"))


func _ashroot_seed() -> void:   # 0.86: grey flecks, like cinders
	for p in [[8, 9], [17, 7], [26, 11], [11, 18], [22, 17], [7, 27], [16, 26], [26, 25], [29, 18]]:
		_ell(p[0], p[1], 2.2, 1.6, Color("5e5a56"))
		_px(int(p[0]) - 1, int(p[1]) - 1, Color("a8a29a"))


func _ashroot() -> void:   # 0.86: a knotted grey root, a few pale hairs, a withered grey tuft
	_poly([Vector2(10, 12), Vector2(24, 10), Vector2(22, 24), Vector2(16, 31), Vector2(12, 24)], Color("6e6a64"))
	_ell(17, 17, 6, 6, Color("8e8a82"))
	_px(14, 14, Color("c8c2b8"))
	_px(20, 20, Color("4a4642"))
	_line(16, 31, 15, 33, Color("5a5650"))
	_line(11, 22, 6, 25, Color("b0aaa0"))
	_line(23, 22, 28, 26, Color("b0aaa0"))
	_line(15, 10, 12, 2, Color("7a7a6a"))
	_line(18, 10, 18, 1, Color("8a8a78"))
	_line(21, 10, 25, 3, Color("7a7a6a"))


func _onion_seed() -> void:   # black angular seeds, wedge-shaped (0.70: the round scatter matched the cabbage's)
	for p in [[7, 8, 1], [16, 6, -1], [26, 9, 1], [11, 16, -1], [22, 15, 1], [6, 25, 1], [16, 23, -1], [26, 22, -1], [12, 30, 1], [22, 29, 1]]:
		var x: float = p[0]
		var y: float = p[1]
		var s: float = p[2]
		_poly([Vector2(x - 2.5 * s, y - 2), Vector2(x + 2.5 * s, y - 1), Vector2(x - 0.5 * s, y + 3)], Color("1c1a1a"))
		_px(int(x - 1 * s), int(y - 1), Color("6a6464"))


func _onion() -> void:   # a golden-brown bulb, a dry tuft on top, roots below
	_ell(17, 20, 10, 10, Color("b06a28"))
	_ell(16, 19, 7, 8, Color("d8903c"))
	_poly([Vector2(14, 11), Vector2(20, 11), Vector2(18, 4), Vector2(16, 4)], Color("b06a28"))
	_line(17, 4, 15, 1, Color("8a5a2b"))
	_line(17, 4, 20, 1, Color("8a5a2b"))
	_line(13, 13, 13, 26, Color("e8b060"))
	for x in [14, 17, 20]:
		_line(x, 30, x + (x - 17) / 2, 33, Color("e0d0a0"))
	_px(13, 16, Color("f8d898"))


func _carrot() -> void:   # a bunch of three, tied, tops up (0.70: roots keep the pack's own carrot)
	for c in [[11, -3.0], [17, 0.0], [23, 3.0]]:
		var x: float = c[0]
		var lean: float = c[1]
		_poly([Vector2(x - 3, 12), Vector2(x + 3, 12), Vector2(x + 0.5 + lean, 31), Vector2(x - 0.5 + lean, 31)], Color("d8641c"))
		_poly([Vector2(x - 2, 12), Vector2(x, 12), Vector2(x - 0.5 + lean * 0.8, 27)], Color("f08a34"))
		for y in [16, 21, 26]:
			_px(int(x + lean * (y - 12) / 19.0) + 1, y, Color("a84810"))
		_line(x, 11, x - 3 + lean, 2, Color("4a8a2a"), 2)
		_line(x, 11, x + 2 + lean, 3, Color("6aaa3a"))
	_box(8, 11, 19, 2, Color("b8a060"))


func _carrot_seed() -> void:   # small ridged brown seeds
	_seeds([[10, 10], [18, 8], [25, 13], [13, 17], [21, 19], [9, 24], [17, 26], [25, 24]], Color("8a6a40"), 1.6, 2.6)


func _rye_bread() -> void:   # a dark round loaf, scored
	_ell(17, 20, 14, 9, Color("4e2e18"))
	_ell(17, 18, 12, 7, Color("6e4226"))
	for x in [11, 17, 23]:
		_line(x - 2, 15, x + 2, 21, Color("3a2010"))
	_px(12, 14, Color("9a6a40"))
	_px(20, 14, Color("9a6a40"))


func _pottage() -> void:   # a bowl of green-brown stew, bits of carrot and onion
	_ell(17, 18, 13, 9, Color("6b4423"))
	_box(3, 8, 28, 10, Color(0, 0, 0, 0))
	_ell(17, 18, 13, 4.2, Color("8a5a2b"))
	_ell(17, 18, 11, 3.0, Color("8a8a3a"))
	for p in [[12, 17, "e07a28"], [20, 18, "e07a28"], [16, 19, "e8d8a0"], [23, 17, "6aa84a"], [9, 18, "6aa84a"]]:
		_px(p[0], p[1], Color(p[2]))
		_px(p[0] + 1, p[1], Color(p[2]))
	_box(8, 26, 18, 2, Color("54341a"))
	for y in [7, 10]:
		_px(15, y, Color("f8eed0"))
		_px(20, y + 1, Color("f8eed0"))


func _salted_meat() -> void:   # 0.87: a slab of red meat packed in a wooden tub, salt crusted white over it
	_ell(17, 27, 13, 4, WOOD_DARK)            # the tub's foot
	_box(5, 14, 24, 13, WOOD)                 # its sides, staved
	for x in [9, 14, 19, 24]:
		_line(x, 15, x, 26, WOOD_DARK)
	_box(5, 18, 24, 2, Color("4a4a46"))       # an iron hoop
	_ell(17, 14, 12, 4, Color("7a2a20"))      # the meat in it
	_ell(15, 13, 8, 2.6, Color("a8443a"))
	_line(10, 13, 22, 15, Color("e8d6c0"))    # a streak of fat
	for p in [[8, 12], [11, 11], [14, 12], [18, 11], [21, 12], [24, 13], [12, 15], [17, 14], [20, 15], [15, 10], [23, 11], [9, 14]]:
		_px(p[0], p[1], Color("f4f4ee"))      # the salt
	_px(16, 12, Color("ffffff"))
	_px(19, 13, Color("ffffff"))


func _salted_fish() -> void:   # 0.87: a fish split and laid flat, pale and stiff with salt, on a board
	_poly([Vector2(2, 26), Vector2(30, 26), Vector2(32, 30), Vector2(4, 30)], WOOD)
	_box(4, 30, 28, 1, WOOD_DARK)
	_poly([Vector2(5, 17), Vector2(12, 10), Vector2(24, 10), Vector2(28, 14), Vector2(28, 21), Vector2(24, 25), Vector2(12, 25)], Color("b8b2a0"))   # the split body
	_poly([Vector2(28, 14), Vector2(33, 10), Vector2(33, 25), Vector2(28, 21)], Color("9a9484"))   # the tail
	_line(8, 17, 27, 17, Color("8a8070"))    # the backbone's line
	for x in range(10, 26, 3):
		_line(x, 13, x + 1, 17, Color("a49c88"))
		_line(x, 21, x + 1, 17, Color("a49c88"))
	_ell(7, 17, 2.5, 3, Color("8a8070"))     # the head
	_px(6, 16, Color("1a1410"))
	for p in [[10, 12], [14, 14], [18, 12], [22, 15], [25, 20], [16, 22], [12, 20], [20, 23], [24, 12], [9, 21], [19, 18]]:
		_px(p[0], p[1], Color("f8f8f2"))     # the salt


func _healing_draught() -> void:   # 0.89: a squat glass flask of deep red draught, a cork, a twist of woundwort tied at the neck
	_ell(16, 21, 9, 8.5, Color("c8d8d8"))        # the glass
	_ell(16, 22.5, 7.6, 6.6, Color("9a1c2a"))    # the draught
	_ell(16, 19.5, 7.0, 2.6, Color("c43040"))    # its surface, catching the light
	_ell(12.5, 24, 2.0, 2.6, Color("b02434"))
	_box(13, 7, 6, 7, Color("c8d8d8"))          # the neck
	_box(14, 8, 4, 5, Color("9a1c2a"))
	_box(12, 3, 8, 5, Color("a87a48"))          # the cork
	_box(12, 3, 8, 1, Color("c89a62"))
	_box(12, 12, 8, 2, Color("5f7d34"))         # woundwort bound round the neck
	_px(20, 13, Color("8a5aa8"))                # its purple flower
	_px(21, 12, Color("8a5aa8"))
	_px(11, 17, Color("f4fbfb"))                # a glint on the glass
	_px(10, 18, Color("f4fbfb"))
	_px(10, 19, Color("e4efef"))


## 0.91: a snare: a peg driven in at the foot, a springy pole bent over from it to a trigger, a noose of
## twisted bark hanging open from the pole's tip over a patch of grass.
func _snare() -> void:
	_ell(17, 29, 13, 3, Color("6f8f3a"))         # the grass it's set on
	_ell(17, 28.5, 10, 1.6, Color("8aab4a"))
	_line(6, 30, 6, 20, WOOD_DARK, 2)            # the peg the pole is bent from
	for i in 22:   # the pole, bent over in an arch
		var t := float(i) / 21.0
		var x := lerpf(6.0, 26.0, t)
		var y := 20.0 - 16.0 * sin(t * PI * 0.62)
		_px(int(x), int(y), HAFT)
		_px(int(x), int(y) + 1, HAFT)
		_px(int(x), int(y) - 1, HAFT_LIT)
	_line(26, 9, 26, 16, LASHING)                # the cord down from the tip
	for i in 16:   # the noose: an open loop of bark cord
		var a := TAU * float(i) / 16.0
		_px(int(round(26.0 + 4.0 * cos(a))), int(round(21.0 + 4.5 * sin(a))), LASHING)
	_px(26, 16, Color("8a6a3a"))                 # the knot
	_line(23, 26, 29, 26, WOOD_LIT)              # the trigger stick across the run


## 1.1 (hf_nets): a fishing net: a mesh of knotted cord hung in a sagging fan from a pole, stone
## sinkers along its foot.
func _net() -> void:
	var cord := Color("c8b27a")
	var knot := Color("8a7448")
	_line(4, 6, 29, 6, HAFT, 2)                  # the pole it hangs from
	_line(4, 5, 29, 5, HAFT_LIT)
	for i in 6:   # the strands down, spreading as they fall
		var x0 := 6.0 + 4.4 * i
		var x1 := 4.0 + 5.2 * i
		_line(x0, 7, x1, 27, cord)
	for j in 5:   # the rows across, sagging toward the middle
		var y := 10.0 + 4.0 * j
		for x in range(5, 30):
			var sag := 1.6 * sin(PI * float(x - 4) / 25.0) * (1.0 + j * 0.3)
			_px(x, int(round(y + sag)), cord)
	for i in 6:
		for j in 5:
			var x := int(round(lerpf(6.0 + 4.4 * i, 4.0 + 5.2 * i, (10.0 + 4.0 * j - 7.0) / 20.0)))
			_px(x, int(round(10.0 + 4.0 * j + 1.6 * sin(PI * float(x - 4) / 25.0) * (1.0 + j * 0.3))), knot)
	for i in 6:   # the sinkers at its foot
		_ell(4.0 + 5.2 * i, 28.5, 1.6, 1.4, STONE)
		_px(int(4.0 + 5.2 * i) - 1, 28, STONE_LIT)


## 1.1 (hf_fish_traps): a fish trap: a basket of withies on its side, a funnel mouth dark at the
## left, hoops round it, narrowing to a tied tail.
func _fish_trap() -> void:
	var withy := Color("b09458")
	var dark := Color("6e5630")
	_ell(16, 29, 13, 2.5, Color("4f7fa8"))       # the water it sits in
	_ell(16, 28.6, 10, 1.2, Color("8fc0e0"))
	_poly([Vector2(5, 9), Vector2(24, 12), Vector2(30, 16), Vector2(30, 19), Vector2(24, 23), Vector2(5, 26)], withy)
	_pattern(withy, dark, func(x, y): return (x + y) % 3 == 0)
	for x in [11, 18, 24]:   # the hoops
		_line(x, 10 + (x - 5) / 6, x, 25 - (x - 5) / 6, dark)
	_ell(6, 17.5, 3, 7.5, Color("2e2618"))       # the funnel mouth
	_ell(6.6, 17.5, 1.4, 4.5, Color("1a140c"))
	_line(30, 16, 32, 15, LASHING)               # the tail tied off
	_line(30, 19, 32, 20, LASHING)


## 0.92: a potion belt: a strap curled in a loop, a flask (the draught's red) in a loop on it; the
## leather one darker, a brass buckle and a second flask.
func _belt(base: Color, lit: Color, dark: Color, buckle: Color, flasks: int) -> void:
	_ring(16, 17, 12, 3.2, dark)
	_ring(16, 17, 11.6, 2.2, base)
	_ring(16, 16.4, 11.8, 0.8, lit)
	_box(24, 13, 6, 8, buckle)                  # the buckle
	_box(25, 14, 4, 6, Color(0, 0, 0, 0))
	_box(26, 16, 1, 3, buckle)
	for i in flasks:
		var x := 9 + i * 8
		_box(x - 1, 20, 6, 3, dark)              # the loop
		_ell(x + 2, 25, 3.2, 3.6, Color("c8d8d8"))
		_ell(x + 2, 25.6, 2.4, 2.6, Color("9a1c2a"))
		_box(x + 1, 19, 3, 3, Color("a87a48"))   # the cork
		_px(x + 1, 24, Color("f4fbfb"))


func _hide_belt() -> void:
	_belt(Color("8a5a32"), Color("b07a48"), Color("5e3a1e"), Color("6a4a2a"), 1)


func _leather_belt() -> void:
	_belt(Color("5e3d24"), Color("7e5434"), Color("3a2414"), Color("c8a860"), 2)


# --- 0.95: Oaksinging's sung works: wood grown into weapons, a leaf of green-gold about each ----

const SUNG_DARK := Color("3e2a14")
const SUNG := Color("6e4a22")
const SUNG_LIT := Color("a67a3e")
const LEAF := Color("7ab04a")
const LEAF_LIT := Color("c8d86a")


func _leaf(cx: float, cy: float) -> void:   # a small leaf sprouting from the wood
	_ell(cx, cy, 2.2, 1.3, LEAF)
	_px(int(cx), int(cy) - 1, LEAF_LIT)


func _ironwood_spear() -> void:   # a dark straight-grained shaft up-right, a long wooden point, a leaf at the binding
	_line(5, 30, 23, 9, SUNG_DARK, 3)
	_line(5, 29, 23, 9, SUNG, 2)
	_line(7, 26, 21, 10, SUNG_LIT)
	_poly([Vector2(22, 10), Vector2(30, 2), Vector2(25, 13)], SUNG_DARK)
	_poly([Vector2(23, 10), Vector2(29, 3), Vector2(25, 11)], SUNG_LIT)
	_leaf(19, 15)
	_leaf(15, 17)


func _heartwood_mace() -> void:   # a haft and a knotted round head of heartwood rings
	_line(6, 30, 17, 15, SUNG_DARK, 3)
	_line(6, 29, 17, 15, SUNG, 2)
	_ell(21, 11, 7.5, 7.5, SUNG_DARK)
	_ell(20.5, 10.5, 6.5, 6.5, SUNG)
	_ring(20.5, 10.5, 4.0, 1.0, SUNG_LIT)
	_ring(20.5, 10.5, 1.6, 1.0, SUNG_DARK)
	for p in [[14, 6], [26, 5], [27, 16], [15, 17]]:
		_px(p[0], p[1], SUNG_DARK)
	_leaf(11, 21)


func _lantern_staff() -> void:   # 0.98: a sung stave, still in leaf, curling at its head round an unlit globe
	_line(8, 31, 19, 9, SUNG_DARK, 3)
	_line(8, 30, 19, 9, SUNG, 2)
	_line(19, 9, 23, 4, SUNG_DARK, 2)
	_line(23, 4, 27, 6, SUNG_DARK, 2)
	_line(27, 6, 27, 11, SUNG_DARK, 2)
	_ell(23, 10, 3.6, 3.6, Color("4a5a4a"))
	_ell(23, 10, 2.6, 2.6, Color("9ab89a"))
	_px(22, 9, Color("d8ecd0"))
	_leaf(11, 23)
	_leaf(15, 16)


func _bark_armour() -> void:   # a jerkin of overlapping bark plates, greened at the edges
	_poly([Vector2(9, 7), Vector2(14, 4), Vector2(20, 4), Vector2(25, 7), Vector2(25, 13), Vector2(26, 28), Vector2(8, 28), Vector2(9, 13)], Color("5c4a2e"))
	_ell(9.5, 8.5, 3, 3, Color("5c4a2e"))
	_ell(24.5, 8.5, 3, 3, Color("5c4a2e"))
	_poly([Vector2(13, 4), Vector2(21, 4), Vector2(17, 11)], Color("2a1c0c"))
	for y in range(10, 28, 4):   # rows of bark scales, each a shade lit along its top
		for x in range(9 + (y / 4) % 2 * 2, 25, 4):
			_box(x, y, 3, 3, Color("7a6440"))
			_line(x, y, x + 2, y, Color("a08a5a"))
	for p in [[9, 12], [25, 12], [9, 24], [25, 24]]:
		_px(p[0], p[1], LEAF)
	_box(8, 26, 19, 2, Color("4a6a2e"))


func _oaksung_glaive() -> void:   # a long pole of pale heartwood up-right, ring-grained, a curved leaf-like blade at its head, its edge glinting green-gold
	_line(3, 31, 21, 13, SUNG_DARK, 3)
	_line(3, 30, 21, 13, Color("c8a45e"), 2)
	_line(4, 29, 20, 13, Color("e8cc8a"))
	for t in [0.15, 0.3, 0.45, 0.6, 0.75, 0.9]:   # the grain's rings along the pole
		_px(int(lerpf(4.0, 20.0, t)), int(lerpf(30.0, 14.0, t)), SUNG)
	# the blade: its back bending up from the pole's line, its edge swelling out and sweeping to the point
	_poly([Vector2(20, 13), Vector2(24, 8), Vector2(26, 5), Vector2(27, 2), Vector2(28, 0), Vector2(31, 2), Vector2(32, 6), Vector2(30, 10), Vector2(27, 13), Vector2(23, 15)], SUNG_DARK)
	_poly([Vector2(22, 13), Vector2(25, 8), Vector2(27, 4), Vector2(28.5, 1.5), Vector2(30.5, 3), Vector2(31, 6), Vector2(29, 10), Vector2(26, 12.5), Vector2(23, 14)], Color("d8b66e"))
	_line(23, 12, 28, 3, Color("b08840"))   # the spine, the grain running up it
	for p in [[30, 4], [30, 6], [29, 8], [28, 10], [26, 12]]:   # the edge, a faint green-gold glint
		_px(p[0], p[1], LEAF_LIT)
	_px(29, 2, Color("f0f0b0"))
	_line(19, 13, 22, 16, LEAF.darkened(0.3), 2)   # a green binding where the blade is grown on
	_leaf(15, 15)
	_ell(3, 31, 1.6, 1.6, SUNG_DARK)


## 0.95: an Oaksung longbow: the longbow's deep curve in pale heartwood, ring-grained, strung
## with hide, a green binding at the grip and a faint green-gold glint along the stave.
func _oaksung_longbow() -> void:
	var wood := Color("c8a45e")
	var light := Color("e8cc8a")
	var string := Color("e8e0c8")
	var a := Vector2(28.0, 3.0)
	var b := Vector2(4.0, 29.0)
	var c := Vector2(6.0, 6.0)
	_line(a.x, a.y, b.x, b.y, string)
	var n := 48
	for i in n + 1:
		var t := float(i) / float(n)
		var p := (1.0 - t) * (1.0 - t) * a + 2.0 * (1.0 - t) * t * c + t * t * b
		var w := 2 if t > 0.15 and t < 0.85 else 1
		for dy in w:
			for dx in w:
				_px(int(p.x) + dx, int(p.y) + dy, wood)
		_px(int(p.x), int(p.y), light)
		if i % 8 == 4 and w == 2:   # the grain's rings
			_px(int(p.x) + 1, int(p.y) + 1, SUNG)
		if i == 10 or i == 38:   # a glint of green-gold near either tip
			_px(int(p.x), int(p.y), LEAF_LIT)
	var m := 0.25 * a + 0.5 * c + 0.25 * b
	_box(int(m.x) - 1, int(m.y) - 1, 3, 3, LEAF.darkened(0.3))
	_px(int(m.x), int(m.y), LEAF_LIT)
	_leaf(int(m.x) + 4, int(m.y) - 1)
