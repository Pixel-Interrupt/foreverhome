extends RefCounted
## Pictures for the sheets' icon rows and lines (0.39, piece U: "icons that I can tap for
## more info rather than a line of text"). Every one is a texture UI.icon or TileArt
## already caches: nothing here draws an image twice.
##
## `of(defs, key)`: "item:<id>", "animal:<id>", "structure:<id>", "field:<stage>" (a field
## bare, sprouting, growing, ripe or failed), "crop:<id>" (its harvest's icon), "spell:<id>"
## (its picture: spell()), "injury:<id>", "disease:<id>" (a small glyph: glyph()); null when
## there is none.
## `stat(id)`: a stat's or a need's picture (0.65), art/stats/FH_stat_<id>.png.
## `figure(world, defs, e)`: a person or an animal as the map draws them.

const TileArt := preload("res://view/tile_art.gd")
const Assets := preload("res://view/assets.gd")   # 1.4: an artist's picture in place of ours
const Hollow := preload("res://sim/systems/hollow.gd")   # 0.86: the hollow mark on a figure
const UI := preload("res://view/ui_theme.gd")
const Clock := preload("res://sim/core/clock.gd")
const GearArt := preload("res://view/gear_art.gd")   # 0.73
const Dyes := preload("res://sim/systems/dyes.gd")   # 1.3: dyed clothes worn colour the tunic
const Aims := preload("res://sim/systems/aims.gd")   # 1.5: a purpose's road


static func of(defs, key: String) -> Texture2D:
	var kind := key.get_slice(":", 0)
	var id := key.get_slice(":", 1)
	match kind:
		"item":
			return UI.icon(defs, id) if defs.has("items", id) else null
		"animal":
			if not defs.has("animals", id):
				return null
			var d: Dictionary = defs.get_def("animals", id)
			return TileArt.animal(d, Color(String(d.get("colour", "#888888"))))
		"structure":
			if not defs.has("structures", id):
				return null
			return TileArt.structure(defs.get_def("structures", id))
		"path":   # 0.53
			return TileArt.path_picture(defs, id) if defs.has("paths", id) else null
		"field":
			if not defs.has("structures", "field"):
				return null
			return TileArt.field(defs.get_def("structures", "field"), id)
		"spell":
			return spell(defs, id)
		"injury", "disease":
			return glyph(defs, kind, id)
		"crop":
			if not defs.has("crops", id):
				return null
			var ys: Array = defs.get_def("crops", id).get("yields", [])
			return UI.icon(defs, String(ys[0].item)) if not ys.is_empty() else null
	return null


static func figure(world, defs, e) -> Texture2D:
	var colour := Color(e.colour) if String(e.colour) != "" else Color("8a7a5a")
	if e.kind == "animal":
		return TileArt.animal(defs.get_def("animals", e.animal), colour)
	var look: Dictionary = defs.get_def("peoples", String(e.people)) if String(e.people) != "" and defs.has("peoples", String(e.people)) else {}
	var hb: int = Hollow.band(e)   # 0.86: skin and hair greyed by the hollow
	var dyed := Dyes.tunic_hex(defs, e)   # 1.3: what they wear on the body, dyed, is their tunic's colour
	if e.id == world.pc or e.ai.has("look"):   # 0.51: a look chosen in the new-world flow stays theirs (an old character too)
		return TileArt.player(look, _dyed_look(e.ai.get("look", {}), dyed), hb)
	return TileArt.villager(e.id, look, is_old(world, defs, e, look), dyed if dyed != "" else cast_colour(world, defs, e), hb)


## 1.3: a chosen look with the tunic dyed (a copy; the look itself as it was when nothing is dyed).
static func _dyed_look(mine: Dictionary, dyed: String) -> Dictionary:
	if dyed == "":
		return mine
	var out := mine.duplicate()
	out["tunic"] = dyed
	return out


## 0.73 (view/dress.gd, view/gear_art.gd): a person as the map draws them now, in what they have
## on and in hand (`dress`: Dress.of); the bare `figure` when nothing shows. Cached by the figure's
## own key and the dress's: made once for each look, never a frame.
static func dressed(world, defs, e, dress: Dictionary) -> Texture2D:
	if e.kind != "person" or dress.parts.is_empty():
		return figure(world, defs, e)
	var look: Dictionary = defs.get_def("peoples", String(e.people)) if String(e.people) != "" and defs.has("peoples", String(e.people)) else {}
	var hb: int = Hollow.band(e)   # 0.86 (also in dress.key: Dress.of)
	var dyed := Dyes.tunic_hex(defs, e)   # 1.3
	if e.id == world.pc or e.ai.has("look"):
		var mine: Dictionary = _dyed_look(e.ai.get("look", {}), dyed)
		var pkey := "player %s %s|%s" % [look.get("id", ""), JSON.stringify(mine) if not mine.is_empty() else "", dress.key]
		return GearArt.dressed(defs, pkey, dress.parts, func(inner: Dictionary) -> Image: return TileArt.player_image(look, mine, _hollow_in(inner, hb)))
	var old := is_old(world, defs, e, look)
	var tunic := dyed if dyed != "" else cast_colour(world, defs, e)
	var vkey := "villager %d %s %s %s|%s" % [e.id, look.get("id", ""), old, tunic, dress.key]
	return GearArt.dressed(defs, vkey, dress.parts, func(inner: Dictionary) -> Image: return TileArt.villager_image(e.id, look, old, tunic, _hollow_in(inner, hb)))


static func _hollow_in(inner: Dictionary, hb: int) -> Dictionary:
	if hb <= 0:
		return inner
	var out := inner.duplicate()
	out["hollow"] = hb
	return out


## 0.45: the colour a person of the map's own cast was given (map.json), kept as their
## shirt; "" for everyone else (newcomers, children, migrants and passers-by were all given
## one shared colour, so theirs is dyed by `TileArt.folk_look`).
static func cast_colour(world, defs, e) -> String:
	if String(e.colour) == "" or world.map_src.is_empty():
		return ""
	for mp in world.map_meta().get("people", []):
		if String(mp.get("name", "")) == e.name and Color(String(mp.get("colour", "#000000"))) == Color(String(e.colour)):
			return Color(String(e.colour)).to_html(false)
	return ""


## 0.45: grey-haired from `TileArt.FOLK_OLD_YEARS` (x their people's lifespan).
static func is_old(world, defs, e, look := {}) -> bool:
	var years := float(world.time - int(e.born)) / float(Clock.year_seconds(defs.config.calendar))
	return years >= TileArt.FOLK_OLD_YEARS * float(look.get("lifespan", 1.0))


## A little picture for what has no sprite (0.31+, moved here from the almanac in 0.39): a
## spell's sigil in its colour, a hurt's red mark, a sickness's green drop. 16 x 16, drawn once.
static var _glyphs := {}
static func glyph(defs, kind: String, id: String) -> Texture2D:
	var key := kind + ":" + id
	if _glyphs.has(key):
		return _glyphs[key]
	var img := Image.create(16, 16, false, Image.FORMAT_RGBA8)
	var col := Color("7fb7d9")
	match kind:
		"spell":
			var t := String(defs.get_def("spells", id).get("effect", {}).get("type", "")) if defs.has("spells", id) else ""
			col = {"bolt": Color("e8743b"), "warmth": Color("f2b33d"), "mend": Color("8fd16a"), "knit": Color("6abf5a"), "keep": Color("9fd3f0"),
					"light": Color("fff3b0"), "ward": Color("7fb0ff"), "art": Color("6a3a6a"), "raise": Color("4a5a50"),
					"quicken": Color("7ccf4a"), "calm": Color("d6a8e8"), "sight": Color("c8dcff")}.get(t, col)
			if defs.has("spells", id) and defs.get_def("spells", id).has("colour"):   # 0.42: a spell's own colour (the bolts tell apart)
				col = Color(String(defs.get_def("spells", id).colour))
			for k in 32:   # a ring
				var a := k * TAU / 32.0
				img.set_pixel(8 + int(round(cos(a) * 6.5)), 8 + int(round(sin(a) * 6.5)), col)
			var h := absi(id.hash())
			for k in 3:   # and a stroke or three across it, from the spell's name
				var x0 := 4 + (h >> (k * 3)) % 8
				for y in range(4, 12):
					img.set_pixel(clampi(x0 + (y - 8) * (1 if k % 2 == 0 else -1) / 3, 0, 15), y, col.lightened(0.2))
		"injury":
			col = Color("c0392b")
			img.fill_rect(Rect2i(6, 3, 4, 10), col)
			img.fill_rect(Rect2i(3, 6, 10, 4), col)
		"disease":
			col = Color("6a9a4a")
			for y in range(3, 14):
				var w := clampi((y - 3) if y < 9 else (14 - y) + 2, 1, 5)
				img.fill_rect(Rect2i(8 - w, y, w * 2, 1), col)
	var tex := ImageTexture.create_from_image(img)
	_glyphs[key] = tex
	return tex


## 0.65: a stat's or a need's picture, drawn by tools/make_ui_icons.gd (`STATS`): melee, ranged,
## damage, two_handed, armour, warmth, time, range, block, tool, light, reach; the needs food,
## water, rest, need_warmth, belonging, comfort, safety, esteem, purpose; mood, hp. Loaded once;
## null when there is none.
static var _stats := {}
static func stat(id: String) -> Texture2D:
	if not _stats.has(id):
		var path := "res://art/stats/FH_stat_%s.png" % id
		var made: Texture2D = Assets.texture("stat:" + id)   # 1.4
		_stats[id] = made if made != null else load(path) if ResourceLoader.exists(path) else null
	return _stats[id]


## 0.82 (the designer: "Skills: an icon per skill"): each skill's picture, from what the game
## already draws for its work (a stat, an item, a spell), so the Skills sheet, the Character sheet
## and anything else showing a skill agree. A skill not listed (new data) falls back to the hammer.
const SKILL_PICTURES := {"foraging": "item:berries", "cooking": "item:pottage", "construction": "item:poles",
		"crafting": "stat:tool", "hunting": "item:rabbit_pelt", "melee": "stat:melee", "ranged": "stat:ranged",
		"social": "stat:belonging", "medicine": "stat:heal", "magic": "spell:glimmer", "smithing": "item:iron",
		"forestry": "item:firewood", "mining": "item:stone", "fishing": "item:raw_fish",
		"calligraphy": "item:ink", "farming": "item:barley", "animal_handling": "item:milk"}

static func skill(defs, id: String) -> Texture2D:
	var key := String(SKILL_PICTURES.get(id, "stat:tool"))
	var tex: Texture2D = stat(key.get_slice(":", 1)) if key.begins_with("stat:") else of(defs, key)
	return tex if tex != null else stat("tool")


## 1.5 (purpose_icons; the designer: "Learn the old ways has the skill bar graph icon, it should be the
## spell icon. Most other purpose icons are the spade... yeah all of those need updating pretty much"):
## a purpose's picture, by the road it is on (its later steps keep it): a picture's key as `of` and
## `stat` read them, or one put together here (`skill`: the craft's own; `crossed`: two swords;
## `family`: one grown and one small; `god`: their god's sign, else a shrine; `barred`: a spell struck
## out). A road not listed (new data) shows nothing of its own: ui_small150_check's `every_purpose_has_its_picture`.
const PURPOSES := {"master_craft": "skill", "partner": "stat:belonging", "friends": "stat:band", "family": "family",
		"build": "item:hammer", "magic": "spell:glimmer", "land": "item:barley", "trade": "item:coin", "warrior": "crossed",
		"forge": "item:iron", "hunt": "animal:deer", "mine": "item:pickaxe", "woods": "item:axe", "water": "item:raw_fish", "gather": "item:berries", "care": "stat:heal", "no_magic": "barred", "faith": "god", "explore": "item:written_map"}
static var _made := {}

## `sk`: the skill a craft's purpose is in; `e`: whose it is (which way they came to a step two roads
## share); `god`: the one they follow ("" none).
static func purpose(defs, id: String, sk := "", e = null, god := "") -> Texture2D:
	var key := String(PURPOSES.get(Aims.road_of(defs, id, e), ""))
	match key:
		"":
			return null
		"skill":
			return skill(defs, sk)
		"god":
			var sign: Texture2D = stat("god_" + god) if god != "" else null
			return sign if sign != null else of(defs, "structure:god_shrine")
		"crossed", "family", "barred":
			if not _made.has(key):
				_made[key] = _put_together(defs, key)
			return _made[key]
	return stat(key.get_slice(":", 1)) if key.begins_with("stat:") else of(defs, key)


static func _put_together(defs, key: String) -> Texture2D:
	var img: Image
	match key:
		"crossed":
			img = _picture_image(stat("melee"))
			var other: Image = img.duplicate()
			other.flip_x()
			img.blend_rect(other, Rect2i(Vector2i.ZERO, other.get_size()), Vector2i.ZERO)
		"family":
			var one := _picture_image(stat("people"))
			img = Image.create(one.get_width(), one.get_height(), false, Image.FORMAT_RGBA8)
			img.blend_rect(one, Rect2i(Vector2i.ZERO, one.get_size()), Vector2i(-one.get_width() / 6, 0))
			var small: Image = one.duplicate()
			small.resize(one.get_width() * 6 / 10, one.get_height() * 6 / 10, Image.INTERPOLATE_NEAREST)
			img.blend_rect(small, Rect2i(Vector2i.ZERO, small.get_size()), one.get_size() - small.get_size())
		"barred":
			img = _picture_image(spell(defs, "glimmer"))
			var far := Vector2(img.get_size()) - Vector2(5, 5)
			_rod(img, Vector2(5, 5), far, 3.4, Color("2a1210"))
			_rod(img, Vector2(5, 5), far, 2.0, Color("d83a3a"))
	return ImageTexture.create_from_image(img)


static func _picture_image(t: Texture2D) -> Image:
	var img: Image = t.get_image().duplicate()
	if img.is_compressed():
		img.decompress()
	img.convert(Image.FORMAT_RGBA8)
	return img


## 0.65: a spell's picture (playtest: "let's find better icons for the spells. Those are thin and
## hard to see, and all look very similar"): art/spells/FH_spell_<id>.png, drawn by
## tools/make_ui_icons.gd, else `spell_fallback`. Loaded or drawn once.
static var _spells := {}
static func spell(defs, id: String) -> Texture2D:
	if not _spells.has(id):
		var path := "res://art/spells/FH_spell_%s.png" % id
		var made: Texture2D = Assets.texture("spell:" + id)   # 1.4
		_spells[id] = made if made != null else load(path) if ResourceLoader.exists(path) else spell_fallback(defs, id)
	return _spells[id]


## The colour a spell is drawn in: its own (`colour` in the data), else its effect's.
const SPELL_COLOURS := {"bolt": "e8743b", "warmth": "f2b33d", "mend": "8fd16a", "knit": "6abf5a", "keep": "9fd3f0",
		"light": "fff3b0", "ward": "7fb0ff", "art": "6a3a6a", "raise": "4a5a50", "quicken": "7ccf4a", "calm": "d6a8e8",
		"sight": "c8dcff", "tend": "e8cf6a", "aura": "d8b040", "enchant": "8fe8ff", "dispel": "8fe0e8", "fyre": "ff7a2a"}


## A spell with no picture of its own (a new one): a 34 x 34 disc in its colour, darker rim and a
## dark outline as the drawn icons have, and a bold sign by its effect's type (else its kind):
## bolt, ward, warmth, mend, knit, keep, light, quicken, calm, sight, art, raise, tend, aura,
## enchant, dispel; anything else a plain star.
static func spell_fallback(defs, id: String) -> Texture2D:
	var d: Dictionary = defs.get_def("spells", id) if defs != null and defs.has("spells", id) else {}
	var t := String(d.get("effect", {}).get("type", ""))
	if not SPELL_COLOURS.has(t) and SPELL_COLOURS.has(String(d.get("kind", ""))):
		t = String(d.get("kind", ""))
	var col := Color(String(d.get("colour", SPELL_COLOURS.get(t, "7fb7d9"))))
	var img := Image.create(34, 34, false, Image.FORMAT_RGBA8)
	_disc(img, 17, 17, 15.5, col.darkened(0.45))
	_disc(img, 17, 17, 13.5, col)
	var ink := col.darkened(0.7) if col.get_luminance() > 0.55 else Color("fdf6e3")
	match t:
		"bolt":
			_shape(img, [Vector2(20, 5), Vector2(10, 19), Vector2(16, 19), Vector2(13, 29), Vector2(24, 14), Vector2(18, 14), Vector2(23, 5)], ink)
		"ward":
			_shape(img, [Vector2(9, 8), Vector2(25, 8), Vector2(25, 17), Vector2(17, 28), Vector2(9, 17)], ink)
		"warmth":
			for k in 8:
				var a := k * PI / 4.0
				_rod(img, Vector2(17, 17) + Vector2(cos(a), sin(a)) * 6.0, Vector2(17, 17) + Vector2(cos(a), sin(a)) * 11.0, 1.2, ink)
			_disc(img, 17, 17, 5.5, ink)
		"mend":
			_shape(img, [Vector2(14, 7), Vector2(20, 7), Vector2(20, 27), Vector2(14, 27)], ink)
			_shape(img, [Vector2(7, 14), Vector2(27, 14), Vector2(27, 20), Vector2(7, 20)], ink)
		"knit":
			_rod(img, Vector2(9, 9), Vector2(25, 25), 2.2, ink)
			_rod(img, Vector2(25, 9), Vector2(9, 25), 2.2, ink)
		"keep":
			_shape(img, [Vector2(11, 11), Vector2(23, 11), Vector2(25, 27), Vector2(9, 27)], ink)
			_shape(img, [Vector2(10, 7), Vector2(24, 7), Vector2(24, 10), Vector2(10, 10)], ink)
		"light":
			_shape(img, [Vector2(17, 4), Vector2(20, 14), Vector2(30, 17), Vector2(20, 20), Vector2(17, 30), Vector2(14, 20), Vector2(4, 17), Vector2(14, 14)], ink)
		"quicken":
			_shape(img, [Vector2(17, 5), Vector2(27, 16), Vector2(21, 16), Vector2(21, 28), Vector2(13, 28), Vector2(13, 16), Vector2(7, 16)], ink)
		"calm":
			for y0 in [12.0, 21.0]:
				for x in range(6, 29):
					_rod(img, Vector2(x, y0 + sin(x * 0.5) * 2.0), Vector2(x + 1, y0 + sin((x + 1) * 0.5) * 2.0), 1.4, ink)
		"sight":
			var pts := []
			for k in 17:
				pts.append(Vector2(5 + k * 1.5, 17 - sin(PI * k / 16.0) * 8.0))
			for k in range(15, 0, -1):
				pts.append(Vector2(5 + k * 1.5, 17 + sin(PI * k / 16.0) * 8.0))
			_shape(img, pts, ink)
			_disc(img, 17, 17, 4.2, col.darkened(0.45))
		"art":
			for k in 3:
				var a := Vector2(17, 17) + Vector2.from_angle(PI / 2 + k * TAU / 3) * 11.0
				var b := Vector2(17, 17) + Vector2.from_angle(PI / 2 + (k + 1) * TAU / 3) * 11.0
				_rod(img, a, b, 1.5, Color("e080ff"))
			_disc(img, 17, 17, 2.5, Color("e080ff"))
		"raise":
			_disc(img, 17, 15, 9.0, ink)
			_shape(img, [Vector2(12, 20), Vector2(22, 20), Vector2(22, 28), Vector2(12, 28)], ink)
			_disc(img, 13.5, 15, 2.6, col)
			_disc(img, 20.5, 15, 2.6, col)
		"tend":
			_shape(img, [Vector2(9, 27), Vector2(10, 16), Vector2(17, 8), Vector2(27, 6), Vector2(25, 17), Vector2(18, 25)], ink)
			_rod(img, Vector2(8, 28), Vector2(22, 12), 0.8, col.darkened(0.45))
		"aura":
			_ring(img, 17, 17, 10.5, 3.0, ink)
			_disc(img, 17, 17, 3.5, ink)
		"enchant":
			_shape(img, [Vector2(17, 6), Vector2(27, 17), Vector2(17, 28), Vector2(7, 17)], ink)
			_rod(img, Vector2(17, 11), Vector2(17, 23), 1.0, col.darkened(0.45))
			_rod(img, Vector2(17, 15), Vector2(13, 12), 1.0, col.darkened(0.45))
			_rod(img, Vector2(17, 15), Vector2(21, 12), 1.0, col.darkened(0.45))
		"dispel":
			_ring(img, 17, 17, 10.5, 3.5, ink)
			_shape(img, [Vector2(17, 17), Vector2(25, 6), Vector2(29, 13)], col)
		_:
			_shape(img, [Vector2(17, 6), Vector2(20, 14), Vector2(28, 17), Vector2(20, 20), Vector2(17, 28), Vector2(14, 20), Vector2(6, 17), Vector2(14, 14)], ink)
	_outline(img, Color("2b1d14"))
	return ImageTexture.create_from_image(img)


## 1.7 (explore_rumours): a place only heard of: the map's own mark for one (view/minimap.gd `rumour_mark`: its colour
## and its square frame), as a picture.
static func rumour() -> Texture2D:
	if not _stats.has("rumour"):
		var img := Image.create(34, 34, false, Image.FORMAT_RGBA8)
		var ink := Color("2c4c8a")
		_shape(img, [Vector2(3, 3), Vector2(31, 3), Vector2(31, 31), Vector2(3, 31)], ink)
		_shape(img, [Vector2(6, 6), Vector2(28, 6), Vector2(28, 28), Vector2(6, 28)], Color("f7ecd0"))
		_rod(img, Vector2(12, 13), Vector2(14, 10), 1.9, ink)
		_rod(img, Vector2(14, 10), Vector2(19, 10), 1.9, ink)
		_rod(img, Vector2(19, 10), Vector2(21, 13), 1.9, ink)
		_rod(img, Vector2(21, 13), Vector2(17, 17), 1.9, ink)
		_rod(img, Vector2(17, 17), Vector2(17, 20), 1.9, ink)
		_disc(img, 17, 24.5, 2.2, ink)
		_stats["rumour"] = ImageTexture.create_from_image(img)
	return _stats["rumour"]


static func _disc(img: Image, cx: float, cy: float, r: float, c: Color) -> void:
	for y in range(maxi(0, int(cy - r) - 1), mini(img.get_height(), int(cy + r) + 2)):
		for x in range(maxi(0, int(cx - r) - 1), mini(img.get_width(), int(cx + r) + 2)):
			if Vector2(x + 0.5 - cx, y + 0.5 - cy).length() <= r:
				img.set_pixel(x, y, c)


static func _ring(img: Image, cx: float, cy: float, r: float, w: float, c: Color) -> void:
	for y in img.get_height():
		for x in img.get_width():
			var d := Vector2(x + 0.5 - cx, y + 0.5 - cy).length()
			if d <= r and d > r - w:
				img.set_pixel(x, y, c)


static func _shape(img: Image, pts: Array, c: Color) -> void:
	var poly := PackedVector2Array(pts)
	for y in img.get_height():
		for x in img.get_width():
			if Geometry2D.is_point_in_polygon(Vector2(x + 0.5, y + 0.5), poly):
				img.set_pixel(x, y, c)


static func _rod(img: Image, a: Vector2, b: Vector2, r: float, c: Color) -> void:
	for y in range(maxi(0, int(minf(a.y, b.y) - r) - 1), mini(img.get_height(), int(maxf(a.y, b.y) + r) + 2)):
		for x in range(maxi(0, int(minf(a.x, b.x) - r) - 1), mini(img.get_width(), int(maxf(a.x, b.x) + r) + 2)):
			var p := Vector2(x + 0.5, y + 0.5)
			if p.distance_to(Geometry2D.get_closest_point_to_segment(p, a, b)) <= r:
				img.set_pixel(x, y, c)


static func _outline(img: Image, line: Color) -> void:   # a dark line round everything drawn
	var src := img.duplicate()
	var w := img.get_width()
	var h := img.get_height()
	for y in h:
		for x in w:
			if src.get_pixel(x, y).a > 0.0:
				continue
			for d: Vector2i in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
				var p := Vector2i(x, y) + d
				if p.x >= 0 and p.y >= 0 and p.x < w and p.y < h and src.get_pixel(p.x, p.y).a > 0.0:
					img.set_pixel(x, y, line)
					break
