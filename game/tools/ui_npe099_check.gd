extends SceneTree
## 0.99, the designer's notes after trying a new start, on the new-world screen (no game under it: the
## screen alone, as main opens it) and on the figure as the map draws it:
##  - npe_gen_progress: while the land and its villages are made, Next reads "Settling the land" with a
##    moving bar, and Next, New seed, Back, the world grid, and the village cards are held; the same
##    seed makes the same land;
##  - npe_where_tiles: "Where in the world" draws every land in its ground (the start land from its real
##    ground once made) and the start village with the land around it in the map's own tiles; a world
##    grid in the game still leaves lands never been to blank;
##  - npe_eye_colour, npe_skin_colour, npe_hair_styles: offered, drawn, kept by the world, and greyed by
##    the hollow as the rest of the figure is;
##  - hide_helmets: Settings' switch leaves the player's head gear off the figure (theirs only), the
##    armour it gives unchanged, off by default, kept in the settings file;
##  - npe_purpose_tier1: "What you live for" offers only the first step of each path.
## Each scenario prints PASS or FAIL with its label, then "ALL PASS" or "FAILED n".
##   godot --path game --fixed-fps 60 --script res://tools/ui_npe099_check.gd   (tests/test_ui_npe099.py: under xvfb-run, 411 x 888)

const Defs := preload("res://sim/defs/defs.gd")
const World := preload("res://sim/state/world.gd")
const NewWorld := preload("res://view/new_world_screen.gd")
const TileArt := preload("res://view/tile_art.gd")
const Mapgen := preload("res://sim/systems/mapgen.gd")
const Atlas := preload("res://sim/systems/atlas.gd")
const Aims := preload("res://sim/systems/aims.gd")
const OldMap := preload("res://view/old_map.gd")
const WorldGrid := preload("res://view/world_grid.gd")
const Dress := preload("res://view/dress.gd")
const Combat := preload("res://sim/systems/combat.gd")
const ScreenSettings := preload("res://view/screen_settings.gd")
const MenuPanel := preload("res://view/menu_panel.gd")
const Newcomer := preload("res://sim/systems/newcomer.gd")
const Peoples := preload("res://sim/systems/peoples.gd")
const Palette := preload("res://view/palette.gd")
const UTC := "2026-01-01T00:00:00Z"

var defs
var nw
var failed := 0
var n := 0
var started := false


func _initialize() -> void:
	defs = Defs.new()
	if not defs.load_dir("res://data"):
		print("data errors:\n" + "\n".join(defs.errors))
		quit(1)


func _process(_delta: float) -> bool:
	n += 1
	if n > 400000:
		print("FAIL timed out")
		quit(1)
	if started or n < 3:
		return false
	started = true
	_run()
	return false


func check(name: String, why: String) -> void:
	print(("PASS " if why == "" else "FAIL ") + name + ("" if why == "" else ": " + why))
	if why != "":
		failed += 1


func _frames(k: int) -> void:
	for i in k:
		await process_frame


func _run() -> void:
	nw = NewWorld.new()
	root.add_child(nw)
	nw.build(Vector2.ZERO, defs)
	check("npe_gen_progress: the land being made holds the buttons and the bar moves", await _gen_progress())
	check("npe_where_tiles: the start's land is drawn in its own tiles", await _where_tiles())
	nw.show_page(nw.pages.find("look"))
	await _frames(2)
	check("npe_eye_colour: eye colours are offered, drawn, kept, and greyed by the hollow", _eyes())
	check("npe_skin_colour: skin tones are offered, drawn, kept, and greyed by the hollow", _skins())
	check("npe_hair_styles: one braid, two braids, shaved, mohawk, and wild are offered and drawn", _hair())
	check("hair_label_fits: every people's hair colour names fit their cells", await _labels_fit())
	check("skin_all_peoples: a people with its own skin has it first, then every skin, and a pick is drawn and kept", await _all_skins())
	nw.show_page(nw.pages.find("aim"))
	await _frames(2)
	check("npe_purpose_tier1: only each path's first step is offered", _aims())
	check("hide_helmets: the switch hides the player's head gear, not its armour", await _helmets())
	print("ALL PASS" if failed == 0 else "FAILED %d" % failed)
	quit(0 if failed == 0 else 1)


func _tap(c: Control) -> void:
	var at := c.get_global_rect().get_center()
	for down in [true, false]:
		var ev := InputEventMouseButton.new()
		ev.button_index = MOUSE_BUTTON_LEFT
		ev.pressed = down
		ev.position = at
		ev.global_position = at
		c.gui_input.emit(ev)


# --- npe_gen_progress --------------------------------------------------------------------------

func _gen_progress() -> String:
	var f: LineEdit = nw.fields.seed
	f.text = "4242"
	f.text_changed.emit("4242")
	await _frames(3)
	if nw.map_ready():
		return "the land was made at once: nothing to wait on"
	if not nw.busy() or not nw._busy:
		return "not held while the land is made"
	if not nw._next.disabled or not String(nw._next.text).begins_with(NewWorld.BUSY_WORDS):
		return "Next should be held and say it: %s (%s)" % [nw._next.text, nw._next.disabled]
	if nw._new_seed == null or not nw._new_seed.disabled:
		return "New seed should be held"
	if not nw._back.disabled:
		return "Back should be held"
	if nw.world_pick.mouse_filter != Control.MOUSE_FILTER_IGNORE:
		return "the world grid should take no taps"
	if nw._sweep == null or not nw._sweep.is_inside_tree():
		return "no bar along Next"
	var was: Vector2 = nw._sweep.position
	var words := String(nw._next.text)
	await _frames(20)
	if nw._sweep == null or nw._sweep.position == was:
		return "the bar doesn't move: %s" % [was]
	var card: Control = nw._cards.get("start:homestead")
	if card == null:
		return "no start card to tap: %s" % [nw._cards.keys()]
	var chose := String(nw.choice.start_place)
	nw.choice.start_place = "nowhere"
	_tap(card)
	var held := String(nw.choice.start_place) == "nowhere"
	nw.choice.start_place = chose
	if not held:
		return "a village card took a tap while the land was made"
	var t0 := Time.get_ticks_msec()
	var dots := {words: true}
	while nw.busy() and Time.get_ticks_msec() - t0 < 600000:
		dots[String(nw._next.text)] = true
		await process_frame
	if nw.busy():
		return "the land was never made"
	await _frames(2)
	if dots.size() < 2:
		return "the dots never counted: %s" % [dots.keys()]
	if nw._next.disabled or String(nw._next.text) != "Next" or nw._new_seed.disabled or nw._back.disabled or nw._sweep != null:
		return "once made, the buttons should be free: %s %s %s" % [nw._next.text, nw._next.disabled, nw._new_seed.disabled]
	if nw.world_pick.mouse_filter != Control.MOUSE_FILTER_STOP:
		return "once made, the world grid should take taps"
	card = nw._cards.get("start:homestead")
	var other := ""
	for k in nw._cards:
		if String(k).begins_with("start:") and String(k) != "start:homestead":
			other = String(k)
			break
	if other == "":
		return "one village only"
	_tap(nw._cards[other])
	if String(nw.choice.start_place) != other.substr(6):
		return "once made, a village card should take a tap: %s" % nw.choice.start_place
	_tap(card)
	# the same seed, the same land: the screen's map as a fresh making of it
	var rows := "\n".join(nw._map_rows)
	Mapgen._made = {}
	var again: Dictionary = Mapgen.make(defs, nw._mseed())
	if "\n".join(again.rows) != rows or JSON.stringify(again.meta.places) != JSON.stringify(nw._map_meta.places):
		return "the land the screen made differs from the seed's"
	return ""


# --- npe_where_tiles ---------------------------------------------------------------------------

func _where_tiles() -> String:
	await _frames(2)
	var lv: TextureRect = nw._land_view
	if lv == null or not lv.visible or lv.texture == null or nw.start_land == null:
		return "no picture of the start's land"
	var img: Image = nw.start_land
	var at: Rect2i = nw.start_land_at
	var t := NewWorld.LAND_PX
	var chars := NewWorld.terrain_chars(defs)
	var area := Rect2i()
	for p in nw._meta().places:
		if String(p.id) == String(nw.choice.start_place):
			area = Rect2i(int(p.area[0]), int(p.area[1]), int(p.area[2]), int(p.area[3]))
	if img.get_size() != at.size * t or at.size != area.size + NewWorld.LAND_ROOM * 2:
		return "picture %s for tiles %s round %s" % [img.get_size(), at, area]
	if not at.has_point(area.get_center()):
		return "the start village %s is not in the picture %s" % [area, at]
	var same := 0
	var tried := 0
	var kinds := {}
	for y in at.size.y:
		for x in at.size.x:
			var tile_at := at.position + Vector2i(x, y)
			if area.has_point(tile_at) and not area.grow(-1).has_point(tile_at):
				continue   # (the ring)
			var id := String(chars.get(nw._map_rows[tile_at.y][tile_at.x], ""))
			kinds[id] = true
			var want: Image = TileArt.terrain_image(defs, id, TileArt.variant(tile_at.x, tile_at.y))
			want.convert(Image.FORMAT_RGBA8)
			want.resize(t, t, Image.INTERPOLATE_BILINEAR)
			tried += 1
			if img.get_region(Rect2i(x * t, y * t, t, t)).get_data() == want.get_data():
				same += 1
	if tried < 50 or same != tried:
		return "%d of %d tiles are the map's own" % [same, tried]
	if kinds.size() < 2:
		return "only one kind of ground: %s" % [kinds.keys()]
	var ring := img.get_pixel((area.position.x - at.position.x) * t, (area.position.y - at.position.y) * t + 3) if at.has_point(area.position) else Color.BLACK
	if at.has_point(area.position) and not ring.is_equal_approx(Palette.HEARTH):
		return "the start village isn't ringed: %s" % ring
	# a picked village redraws it there
	var other := ""
	for p in nw._meta().places:
		var a := Rect2i(int(p.area[0]), int(p.area[1]), int(p.area[2]), int(p.area[3]))
		if not at.has_point(a.get_center()):
			other = String(p.id)
			break
	if other != "":
		nw.tap("start:" + other)
		if nw.start_land_at == at:
			return "picking %s didn't move the picture" % other
		nw.tap("start:homestead")
	# the world grid: every land drawn on this screen, the start land from its real ground
	var grid: WorldGrid = nw.world_pick
	grid.queue_redraw()
	await _frames(3)
	var lands: int = nw.world_atlas().maps.size()
	if grid.pictures_drawn.size() != lands:
		return "the grid drew %d of %d lands" % [grid.pictures_drawn.size(), lands]
	if nw._map_thumb == "" or OldMap.thumb_of(nw.world_atlas(), String(nw.choice.cell)) != nw._map_thumb:
		return "the start land isn't drawn from its real ground"
	# ...and in the game, as before: a land never been to is blank
	var plain := WorldGrid.new()
	plain.defs = defs
	plain.custom_minimum_size = Vector2(300, 0)
	root.add_child(plain)
	plain.show_atlas(nw.world_atlas(), String(nw.choice.cell))
	plain.queue_redraw()
	await _frames(3)
	var drawn: int = plain.pictures_drawn.size()
	plain.queue_free()
	if drawn != 0:
		return "the game's world grid drew %d lands never been to" % drawn
	return ""


# --- the look ----------------------------------------------------------------------------------

func _img(look: Dictionary, people := {}, hollow := 0) -> Image:
	return TileArt.player_image(people, look, {"hollow": hollow} if hollow > 0 else {})


func _eyes() -> String:
	var want := ["brown", "hazel", "blue", "green", "grey", "dark", "purple", "violet", "pink", "gold"]
	for id in want:
		if not nw._choices.has("eyes:" + id):
			return "%s eyes not offered" % id
	var before: PackedByteArray = nw._preview.texture.get_image().get_data() if nw._preview.texture.get_image() != null else PackedByteArray()
	nw.tap("eyes:violet")
	if String(nw.choice.eyes) != "violet" or String(nw.opts().pc.get("eyes", "")) != "violet" or String(nw.look().get("eyes", "")) != "violet":
		return "violet not chosen: %s" % [nw.opts().pc]
	var after: Image = nw._preview.texture.get_image()
	if after != null and not before.is_empty() and after.get_data() == before:
		return "the figure didn't change"
	var violet := Color("#" + String(TileArt.PLAYER_EYES.filter(func(e): return e[0] == "violet")[0][2]))
	var lk := {"tunic": "3f8f8a", "hair": "braid:brown", "skin": 1, "eyes": "violet"}
	var im := _img(lk)
	for at in TileArt.EYES_AT:
		if not im.get_pixelv(at).is_equal_approx(violet):
			return "the eye at %s is %s, not violet" % [at, im.get_pixelv(at)]
	var old := _img({"tunic": "3f8f8a", "hair": "braid:brown", "skin": 1})
	var sheet := TileArt._cut(TileArt.FOLK, Vector2i(TileArt.FOLK_PLAYER.body.x, 1))
	if not old.get_pixelv(TileArt.EYES_AT[0]).is_equal_approx(sheet.get_pixelv(TileArt.EYES_AT[0])):
		return "a look with no eyes chosen should be drawn as before"
	var gone := _img(lk, {}, 4)
	var e2 := gone.get_pixelv(TileArt.EYES_AT[0])
	if e2.is_equal_approx(violet) or e2.s >= violet.s:
		return "the hollow should grey the eyes: %s" % e2
	var w := World.new()
	w.found(defs, 7, UTC, true, {"pc": {"name": "Ash", "eyes": "violet", "hair": "wild:brown", "skin": 11}})
	if String(w.pc_entity().ai.get("look", {}).get("eyes", "")) != "violet":
		return "the world didn't keep the eyes: %s" % [w.pc_entity().ai.get("look", {})]
	var e = w.pc_entity()
	e.ai.erase("look")
	Newcomer._dress_as_chosen(w, defs, e, {"eyes": "gold", "skin": 9})
	if String(e.ai.get("look", {}).get("eyes", "")) != "gold":
		return "a new character didn't keep the eyes"
	return ""


func _skins() -> String:
	var n_skin := TileArt.skin_count()
	if n_skin < TileArt.FOLK_BODIES.size() + 8:
		return "only %d skins" % n_skin
	for i in n_skin:
		if not nw._choices.has("skin:%d" % i):
			return "skin %d not offered" % i
	var groups := {"grey": false, "purple": false, "green": false, "blue": false}
	for hex in TileArt.PLAYER_SKINS:
		var c := Color(String(hex))
		var h := c.h * 360.0
		if c.s < 0.12:
			groups.grey = true
		elif h >= 260.0 and h < 320.0:
			groups.purple = true
		elif h >= 70.0 and h < 160.0:
			groups.green = true
		elif h >= 190.0 and h < 260.0:
			groups.blue = true
	if groups.values().has(false):
		return "tones missing: %s" % [groups]
	var k := TileArt.FOLK_BODIES.size() + 3   # a purple
	nw.tap("skin:%d" % k)
	if int(nw.opts().pc.skin) != k:
		return "the tone wasn't chosen"
	var tone := Color("#" + String(TileArt.PLAYER_SKINS[3]))
	var im := _img({"skin": k})
	var face := im.get_pixel(7, 4)
	if absf(face.r - tone.r) > 0.02 or absf(face.g - tone.g) > 0.02 or absf(face.b - tone.b) > 0.02:
		return "the face is %s, not %s" % [face.to_html(false), tone.to_html(false)]
	var gone := _img({"skin": k}, {}, 4).get_pixel(7, 4)
	if gone.s >= face.s * 0.8:
		return "the hollow should grey the tone: %s" % gone.to_html(false)
	var elf: Dictionary = defs.get_def("peoples", "elf")
	if _img({"skin": k}, elf).get_data() != _img({"skin": 0}, elf).get_data():
		return "a people's own skin should win over a tone (a look from before 1.2.1, no skin_over)"
	var w := World.new()
	w.found(defs, 7, UTC, true, {"pc": {"name": "Ash", "skin": n_skin - 1}})
	if int(w.pc_entity().ai.look.get("skin", -1)) != n_skin - 1:
		return "the world didn't keep the last tone: %s" % [w.pc_entity().ai.look]
	return ""


## 1.2.1 (hair_label_fits): on every people's look page, each picture's words wrap inside its cell:
## no word wider than the cell, at most two lines, and the cell tall enough for them.
func _labels_fit() -> String:
	for pid in defs.ids("peoples"):
		nw.show_page(nw.pages.find("you"))
		await _frames(1)
		nw.tap("people:" + String(pid))
		nw.show_page(nw.pages.find("look"))
		await _frames(2)
		for key in nw._cards:
			if not (String(key).begins_with("shade:") or String(key).begins_with("cut:") or String(key).begins_with("eyes:")):
				continue
			var cell: Control = nw._cards[key]
			for l in cell.find_children("*", "Label", false, false):
				var font: Font = l.get_theme_font("font")
				var fs: int = l.get_theme_font_size("font_size")
				for word in String(l.text).split(" "):
					if font.get_string_size(word, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x > cell.custom_minimum_size.x:
						return "%s %s: \"%s\" is wider than its cell" % [pid, key, word]
				if l.autowrap_mode == TextServer.AUTOWRAP_OFF or l.size.x > cell.custom_minimum_size.x:
					return "%s %s: the words don't wrap inside the cell" % [pid, key]
				if l.get_line_count() > 2 or l.position.y + l.get_line_count() * font.get_height(fs) > cell.custom_minimum_size.y + 1.0:
					return "%s %s: \"%s\" runs past the cell (%d lines)" % [pid, key, l.text, l.get_line_count()]
	nw.show_page(nw.pages.find("you"))
	nw.tap("people:" + Peoples.default_id(defs))
	nw.show_page(nw.pages.find("look"))
	await _frames(2)
	return ""


## 1.2.1 (skin_all_peoples; the designer: "it only works for humans. Add all options to all races").
func _all_skins() -> String:
	nw.show_page(nw.pages.find("you"))
	await _frames(1)
	nw.tap("people:elf")
	nw.show_page(nw.pages.find("look"))
	await _frames(2)
	if int(nw.choice.skin) != nw.OWN_SKIN:
		return "an elf doesn't begin with their own skin: %s" % nw.choice.skin
	if not nw._choices.has("skin:%d" % nw.OWN_SKIN):
		return "the elf's own skin isn't offered"
	for i in TileArt.skin_count():
		if not nw._choices.has("skin:%d" % i):
			return "skin %d not offered to an elf" % i
	if nw.opts().pc.has("skin") or nw.opts().pc.has("skin_over"):
		return "their own skin should write no skin: %s" % [nw.opts().pc]
	var elf: Dictionary = defs.get_def("peoples", "elf")
	var own := TileArt.player_image(elf, nw.look()).get_pixel(7, 4)
	var k := TileArt.FOLK_BODIES.size() + 5   # a green
	nw.tap("skin:%d" % k)
	var pc: Dictionary = nw.opts().pc
	if int(pc.get("skin", -1)) != k or int(pc.get("skin_over", 0)) != 1:
		return "the tone wasn't chosen over the elf's: %s" % [pc]
	var tone := Color("#" + String(TileArt.PLAYER_SKINS[5]))
	var face := TileArt.player_image(elf, nw.look()).get_pixel(7, 4)
	if absf(face.r - tone.r) > 0.02 or absf(face.g - tone.g) > 0.02 or absf(face.b - tone.b) > 0.02:
		return "the elf's face is %s, not the tone %s" % [face.to_html(false), tone.to_html(false)]
	nw.tap("skin:0")
	var sheet0 := TileArt.player_image(elf, nw.look()).get_pixel(7, 4)
	if sheet0 == own or sheet0 != TileArt.player_image({}, {"skin": 0}).get_pixel(7, 4):
		return "a sheet skin chosen for an elf isn't drawn untinted: %s" % sheet0.to_html(false)
	nw.tap("skin:%d" % k)
	var w := World.new()
	w.found(defs, 7, UTC, true, {"pc": nw.opts().pc})
	var lk: Dictionary = w.pc_entity().ai.look
	if int(lk.get("skin", -1)) != k or int(lk.get("skin_over", 0)) != 1:
		return "the world didn't keep the elf's chosen skin: %s" % [lk]
	var e = Newcomer.make(w, defs, "Thistle", false, nw.opts().pc)
	if int(e.ai.get("look", {}).get("skin_over", 0)) != 1:
		return "a newcomer didn't keep the chosen skin: %s" % [e.ai.get("look")]
	nw.show_page(nw.pages.find("you"))
	nw.tap("people:" + Peoples.default_id(defs))
	if defs.get_def("peoples", Peoples.default_id(defs)).has("skin") or int(nw.choice.skin) < 0:
		return "back to the default people, the skin isn't a real one: %s" % nw.choice.skin
	nw.show_page(nw.pages.find("look"))
	await _frames(2)
	return ""


func _hair() -> String:
	var offered := TileArt.PLAYER_CUTS.map(func(c): return String(c[0]))
	for id in ["braid", "braids", "shaved", "mohawk", "wild"]:
		if not id in offered or not nw._choices.has("cut:" + id):
			return "%s not offered" % id
	if nw._choices.has("cut:plaits"):
		return "plaits is two braids now: not offered twice"
	var lk := func(cut: String) -> Dictionary: return {"tunic": "3f8f8a", "hair": cut + ":brown", "skin": 1}
	var one := _img(lk.call("braid"))
	var two := _img(lk.call("braids"))
	if one.get_data() == two.get_data():
		return "a braid and braids look the same"
	# two braids: hair down both sides below the shoulders (rows 9-11), one braid: one side alone
	var sides := func(im: Image) -> Array:
		var l := 0
		var r := 0
		for y in range(9, 12):
			for x in 16:
				if im.get_pixel(x, y).a > 0.5:
					if x < 8:
						l += 1
					else:
						r += 1
		return [l, r]
	var s1: Array = sides.call(_layer_of("braid"))
	var s2: Array = sides.call(_layer_of("braids"))
	if not ((s1[0] > 0) != (s1[1] > 0)) or s2[0] == 0 or s2[1] == 0:
		return "one braid %s, two braids %s (left, right)" % [s1, s2]
	if _img(lk.call("plaits")).get_data() != two.get_data():
		return "an older plaits look should read as two braids"
	var looks := {}
	for id in ["short", "long", "braid", "braids", "shaved", "mohawk", "wild"]:
		looks[_img(lk.call(id)).get_data()] = id
	if looks.size() != 7:
		return "some cuts look alike: %s" % [looks.values()]
	var count := func(im: Image) -> int:
		var k := 0
		for y in 16:
			for x in 16:
				if im.get_pixel(x, y).a > 0.0:
					k += 1
		return k
	var shaved := TileArt.drawn_hair("shaved", Vector2i(19, 0))
	var mohawk := TileArt.drawn_hair("mohawk", Vector2i(19, 0))
	var wild := TileArt.drawn_hair("wild", Vector2i(19, 0))
	var short := TileArt._cut(TileArt.FOLK, Vector2i(19, 0))
	var long := TileArt._cut(TileArt.FOLK, Vector2i(20, 0))
	if count.call(shaved) > count.call(short) or shaved.get_pixel(8, 3).a >= 1.0:
		return "shaved should be a thin stubble"
	if mohawk.get_pixel(8, 0).a == 0.0 or mohawk.get_pixel(5, 3).a > 0.0 or mohawk.get_pixel(12, 3).a > 0.0:
		return "a mohawk is a crest down the middle, the sides bare"
	if count.call(wild) <= count.call(long):
		return "wild hair should be bigger than long"
	for at in TileArt.EYES_AT:
		var p: Vector2i = at - TileArt.LAYER
		for cut in [shaved, mohawk, wild]:
			if cut.get_pixelv(p).a > 0.0:
				return "a drawn cut hides the eyes"
	if _img({"hair": "wild:dark"}).get_data() == _img({"hair": "wild:brown"}).get_data():
		return "a drawn cut takes no colour"
	var elf: Dictionary = defs.get_def("peoples", "elf")
	var h0 := "#" + String(elf.hair[0]).trim_prefix("#")
	var h1 := "#" + String(elf.hair[1]).trim_prefix("#")
	if _img({"hair": "mohawk:" + h0}, elf).get_data() == _img({"hair": "mohawk:" + h1}, elf).get_data():
		return "a people's own hair colour doesn't tint a drawn cut"
	if _img({"hair": "wild:brown"}, {}, 4).get_data() == _img({"hair": "wild:brown"}).get_data():
		return "the hollow doesn't grey a drawn cut"
	nw.tap("cut:mohawk")
	if not String(nw.opts().pc.hair).begins_with("mohawk:"):
		return "the mohawk wasn't chosen"
	nw.show_page(nw.pages.find("ready"))
	var t := ""
	for l in nw.find_children("*", "Label", true, false):
		t += String(l.text) + " | "
	nw.show_page(nw.pages.find("look"))
	if not ("in a mohawk" in t and "violet eyes" in t):
		return "Ready doesn't say the hair and eyes: %s" % t.left(400)
	return ""


## The hair layer alone of a cut (the brown block), as the figure lays it.
func _layer_of(cut: String) -> Image:
	for c in TileArt.PLAYER_CUTS:
		if c[0] == cut:
			return TileArt._cut(TileArt.FOLK, Vector2i(19, 0) + (c[2] as Vector2i))
	return Image.create(16, 16, false, Image.FORMAT_RGBA8)


# --- npe_purpose_tier1 -------------------------------------------------------------------------

func _aims() -> String:
	var firsts := 0
	for gid in defs.ids("goals"):
		var shown: bool = nw._choices.has("aim:" + String(gid))
		var first: bool = Aims.tier(defs, String(gid)) <= 1
		if shown != first:
			return "%s (tier %d) %s" % [gid, Aims.tier(defs, String(gid)), "shown" if shown else "not shown"]
		if first:
			firsts += 1
	if firsts < 5 or not nw._choices.has("aim:"):
		return "only %d first steps, or no Decide later" % firsts
	return ""


# --- hide_helmets ------------------------------------------------------------------------------

func _helmets() -> String:
	var was_path := ScreenSettings.settings_path
	ScreenSettings.settings_path = "user://settings_npe099_check.cfg"
	DirAccess.remove_absolute(ProjectSettings.globalize_path(ScreenSettings.settings_path))
	ScreenSettings.load_setting()
	var why := await _helmets_in()
	DirAccess.remove_absolute(ProjectSettings.globalize_path(ScreenSettings.settings_path))
	ScreenSettings.settings_path = was_path
	ScreenSettings.load_setting()
	return why


func _helmets_in() -> String:
	if ScreenSettings.is_helmet_hidden():
		return "should be off for a new player"
	var w := World.new()
	w.found(defs, 7, UTC, true, {})
	w._defs = defs
	var pc = w.pc_entity()
	pc.action = null
	pc.inventory.append({"item": "iron_cap", "qty": 1, "spoil": 0.0})
	var mate = null
	for e in w.entities.values():
		if e.kind == "person" and e.alive and e.id != w.pc:
			mate = e
			break
	if mate == null:
		return "nobody else to dress"
	mate.action = null
	mate.inventory.append({"item": "iron_cap", "qty": 1, "spoil": 0.0})
	var heads := func(e) -> bool: return Dress.of(w, defs, e).parts.any(func(p): return String(p[0]) == "head")
	if not heads.call(pc) or not heads.call(mate):
		return "the iron cap isn't drawn to begin with"
	var armour: int = Combat.armour_of(defs, pc, w)
	var sig0: int = Dress.sig(w, pc)
	var menu := MenuPanel.new()
	root.add_child(menu)
	menu.build(Vector2.ZERO, false)
	await _frames(2)
	var b: Button = menu.helmet_button
	if b == null or not String(b.text).ends_with("off"):
		return "no switch in Settings, or not off: %s" % (b.text if b != null else "none")
	b.pressed.emit()
	var why := ""
	if not ScreenSettings.is_helmet_hidden() or not String(b.text).ends_with("on"):
		why = "the switch didn't turn on: %s" % b.text
	elif heads.call(pc):
		why = "the player's cap is still drawn"
	elif not heads.call(mate):
		why = "everyone else's cap should still be drawn"
	elif Combat.armour_of(defs, pc, w) != armour:
		why = "the cap's armour changed: %d to %d" % [armour, Combat.armour_of(defs, pc, w)]
	elif Dress.sig(w, pc) == sig0:
		why = "the map wouldn't notice the switch (the dress's fingerprint is the same)"
	else:
		var cfg := ConfigFile.new()
		cfg.load(ScreenSettings.settings_path)
		ScreenSettings.hide_helmet = false
		ScreenSettings.load_setting()
		if not bool(cfg.get_value("view", "hide_helmet", false)) or not ScreenSettings.hide_helmet:
			why = "the choice isn't kept in the settings file"
		else:
			b.pressed.emit()
			if ScreenSettings.is_helmet_hidden() or not heads.call(pc):
				why = "off again, the cap should be drawn"
	menu.queue_free()
	return why
