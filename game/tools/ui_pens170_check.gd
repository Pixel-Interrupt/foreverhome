extends SceneTree
## 1.7 (pen_front_over; the designer: a beast at the front of its pen looked as if it had got out): on the
## real screen, the front of a pen is drawn over whoever stands in it and under whoever stands before it.
## Two pens side by side and one in need of repair, in summer and in winter: the front rails' own pixels
## are looked at with the beasts there and with them gone (the same: the rail is over them), the gaps
## between the rails (changed: the beast shows through); the player in the pen likewise; someone before
## the fence with the fronts on and off (the same: nothing of the fence is over them). And a full pen
## standing still costs nothing. view/map_view.gd (`_take_fronts`, `_pen_order`).
##   xvfb-run -a godot --path game --rendering-driver opengl3 --resolution 411x888 --fixed-fps 60 \
##       --script res://tools/ui_pens170_check.gd -- --world-dir /abs/dir --no-new-world --no-title --shots /abs/dir

const Livestock := preload("res://sim/systems/livestock.gd")
const Animals := preload("res://sim/systems/animals.gd")
const Tiers := preload("res://sim/systems/tiers.gd")
const Clock := preload("res://sim/core/clock.gd")
const ScreenSettings := preload("res://view/screen_settings.gd")
const T := preload("res://view/tile_art.gd").TILE

const RAILS := [5, 6, 7, 8, 11, 12, 13, 14]   # the front tile's rows that are rail right across (the pen's look)
const GAP := [9, 10]                          # ...and the gap between, beside the gate

var m
var n := 0
var failed := 0
var started := false
var shots := ""
var at := Vector2i.ZERO


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var i := args.find("--shots")
	if i >= 0 and i + 1 < args.size():
		shots = String(args[i + 1])
		DirAccess.make_dir_recursive_absolute(shots)
	m = load("res://view/main.tscn").instantiate()
	root.add_child(m)


func check(name: String, ok: bool, why := "") -> void:
	print(("PASS " if ok else "FAIL ") + name + ("" if ok else ": " + why))
	if not ok:
		failed += 1


func _process(_delta: float) -> bool:
	n += 1
	if n > 20000:
		print("FAIL timed out")
		quit(1)
	if m.world == null or m.hud == null or m._booting or n < 5 or started:
		return false
	started = true
	_run()
	return false


func _frames(k: int) -> void:
	for i in k:
		await process_frame


func _look(name := "") -> Image:
	await _frames(12)
	await RenderingServer.frame_post_draw
	var img := root.get_texture().get_image()
	if name != "" and shots != "":
		img.save_png(shots.path_join(name + ".png"))
	return img


## How many of the picture's pixels at rows `rows` of tile `p` (columns 3 to 12: clear of the posts)
## differ between two looks: [that many, of how many].
func _changed(a: Image, b: Image, p: Vector2i, rows: Array, cols := range(3, 13)) -> Array:
	var tr: Transform2D = m.map_view.get_global_transform_with_canvas()
	var k := 0
	for y in rows:
		for x in cols:
			var q := Vector2i(tr * (Vector2(p * T) + Vector2(x + 0.5, y + 0.5)))
			var c := a.get_pixelv(q)
			var d := b.get_pixelv(q)
			if absf(c.r - d.r) + absf(c.g - d.g) + absf(c.b - d.b) > 0.06:
				k += 1
	return [k, rows.size() * cols.size()]


func _sprites_shown(list: Array, on: bool) -> void:
	for a in list:
		m.map_view._people[a.id].visible = on


## 1.7 (cart_before_fence; the designer: "but now so is the top part of the oxcart"): an oxcart before the fence,
## standing there and being driven by, has the whole of its top over the fence.
func _cart_before(w, defs, mv, pc) -> void:
	var Rafts = load("res://sim/systems/rafts.gd")
	pc.pos = at + Vector2i(1, 5)
	pc.action = null
	mv.centre()
	await _frames(20)
	mv._camera.reset_smoothing()
	var cart: Dictionary = w.add_structure(defs, "oxcart", at + Vector2i(1, 3))
	cart["face"] = [1, 0]
	await _frames(20)
	for how in ["standing", "driven"]:
		if how == "driven":
			pc.pos = at + Vector2i(1, 4)
			var Cart = load("res://sim/systems/oxcarts.gd")
			cart["owner"] = Rafts.home_of(w, pc)
			var cow = Livestock.keep(w, defs, "cow", "homestead", at + Vector2i(2, 4), 1)
			if cow == null:
				cow = Livestock.owned(w, "homestead")[-1]
			Cart.hitch_now(w, cart, cow)
			var why: String = Rafts.board(w, defs, pc, int(cart.id))
			check("the cart is boarded", why == "", why)
			pc.pos = at + Vector2i(1, 3)
			mv.centre()
			await _frames(20)
			mv._camera.reset_smoothing()
		var with: Image = await _look("pens_cart_%s" % how)
		var bare: Image = with
		if how == "driven":   # (its driver sits on it: looked at against the same with no fence, not against its picture)
			for c in mv._pen_fronts.get_children():
				if c != mv._carts:
					c.visible = false
			bare = await _look()
			for c in mv._pen_fronts.get_children():
				c.visible = true
		var drawn := 0
		var hidden := 0
		var tr: Transform2D = mv.get_global_transform_with_canvas()
		var spr: Sprite2D = mv._built_drawn.sprite_of.get(cart.id) if how == "standing" else mv._hull_of.get(w.pc)
		var img: Image = spr.texture.get_image()
		for y in range(0, T):
			for x in range(-T, 2 * T):
				var on := Vector2((at.x + 1) * T + x + 0.5, (at.y + 2) * T + y + 0.5)
				var q := Vector2i((on - spr.position - spr.offset).floor())
				if not Rect2i(Vector2i.ZERO, img.get_size()).has_point(q) or img.get_pixelv(q).a < 0.99:
					continue
				drawn += 1
				var c := with.get_pixelv(Vector2i(tr * on))
				var want := img.get_pixelv(q) if how == "standing" else bare.get_pixelv(Vector2i(tr * on))
				if absf(c.r - want.r) + absf(c.g - want.g) + absf(c.b - want.b) > 0.06:
					hidden += 1
		check("a cart %s before the fence has its top over it" % how, drawn >= 20 and hidden == 0, "%d of %d of its pixels there are hidden" % [hidden, drawn])
	Rafts.leave(w, defs, pc)
	w.structures.erase(cart)
	w.index_structures(defs)
	pc.pos = at + Vector2i(4, 5)
	mv.centre()
	await _frames(20)


func _run() -> void:
	var w = m.world
	var defs = m.defs
	var mv = m.map_view
	var pc = w.pc_entity()
	if m.season_card.visible:
		m.season_card.hide()
	ScreenSettings.settings_path = m.store.dir.path_join("settings_pens170.cfg")
	for a in Livestock.owned(w, "homestead"):
		Animals.remove(w, a)
	at = Vector2i(pc.pos.x - 3, pc.pos.y - 6)
	while w.structures.any(func(s): return Rect2i(at - Vector2i(2, 2), Vector2i(13, 8)).has_point(Vector2i(int(s.pos[0]), int(s.pos[1])))) and at.y > 6:
		at.y -= 1
	for dy in range(-1, 6):
		for dx in range(-1, 11):
			w.map.set_terrain(at + Vector2i(dx, dy), "grass")
			mv.repaint_tile(at + Vector2i(dx, dy))
	for id in w.entity_ids():   # (nobody else about, and no offers)
		var e = w.entities[id]
		if e != pc and e.pos != null and e.kind == "person":
			e.pos = at + Vector2i(-1, 30)
			e.ai["offered_at"] = w.time + 30 * Clock.DAY
	var left: Dictionary = w.add_structure(defs, "pen", at)
	var right: Dictionary = w.add_structure(defs, "pen", at + Vector2i(3, 0))
	var worn: Dictionary = w.add_structure(defs, "pen", at + Vector2i(7, 0))
	worn["condition"] = 20
	pc.pos = at + Vector2i(4, 5)
	var beasts := []
	for p in [[0, 2], [1, 2], [4, 2], [7, 2], [8, 1], [5, 0]]:
		var a = Livestock.keep(w, defs, "cow" if p != [1, 2] else "goat", "homestead", at + Vector2i(int(p[0]), int(p[1])), 1)
		if a == null:
			a = Livestock.owned(w, "homestead")[-1]
		beasts.append(a)
	var season_days := int(defs.config.calendar.season_days)
	var who = null
	for id in w.entity_ids():
		if w.entities[id].kind == "person" and id != w.pc and w.entities[id].alive:
			who = w.entities[id]
			break
	for season in [["summer", 1], ["winter", 3]]:
		w.time = (season_days * int(season[1]) + 40 * season_days * 4) * Clock.DAY + 12 * Clock.HOUR
		w.weather["sky"] = "fair"
		if m.season_card.visible:
			m.season_card.hide()
		Tiers.update(w, defs)
		var i := 0
		for p in [[0, 2], [1, 2], [4, 2], [7, 2], [8, 1], [5, 0]]:
			beasts[i].pos = at + Vector2i(int(p[0]), int(p[1]))
			beasts[i].action = null
			beasts[i].ai.erase("step_from")
			i += 1
		who.pos = at + Vector2i(-1, 30)
		pc.pos = at + Vector2i(4, 5)
		mv.centre()
		m._refresh_hud()
		await _frames(20)
		if m.season_card.visible:
			m.season_card.hide()
		if m.sheet.visible:
			m.sheet.close()
		var with: Image = await _look("pens_%s" % season[0])
		_sprites_shown(beasts, false)
		var without: Image = await _look()
		_sprites_shown(beasts, true)
		for c in [["in the corner", [0, 2]], ["at the gate", [1, 2]], ["in the pen joined on", [4, 2]], ["in the worn pen", [7, 2]]]:
			var p := at + Vector2i(int(c[1][0]), int(c[1][1]))
			var over := _changed(with, without, p, RAILS)
			check("%s, %s: the front rail is over the beast" % [season[0], c[0]], int(over[0]) <= 4, "%d of %d of the rail's pixels are the beast's" % over)
			var shows := _changed(with, without, p, range(0, 5) + GAP)
			check("%s, %s: the beast shows behind it" % [season[0], c[0]], int(shows[0]) >= 6, "%d of %d" % shows)
		# the back stays as it is: the beast at the back is over the back rail
		var back := _changed(with, without, at + Vector2i(5, 0), RAILS)
		check("%s: the back fence stays under them" % season[0], int(back[0]) >= 20, "%d of %d" % back)
		# someone before the fence, walking by: nothing of the fence over them
		who.pos = at + Vector2i(0, 3)
		who.tier = 1
		_sprites_shown(beasts, false)
		var by: Image = await _look("pens_%s_before" % season[0])
		var fronts = mv.get("_pen_fronts")
		if fronts != null:
			fronts.visible = false
		var bare: Image = await _look()
		if fronts != null:
			fronts.visible = true
		var hid := _changed(by, bare, at + Vector2i(0, 2), range(0, 16), range(16))
		check("%s: someone before the fence is in front of it" % season[0], fronts != null and mv._people[who.id].get_index() > fronts.get_index() and int(hid[0]) == 0,
				"no fronts" if fronts == null else "%d pixels of the fence over them" % hid[0])
		# ...and gone in at the gate, behind it; and the player likewise
		who.pos = at + Vector2i(1, 2)
		pc.pos = at + Vector2i(3, 2)
		await _frames(20)
		m.map_view._camera.reset_smoothing()   # (the camera glides after the player: there before the two looks)
		var inside: Image = await _look("pens_%s_people_inside" % season[0])
		mv._people[who.id].visible = false
		mv.hide_pc = true
		var gone: Image = await _look()
		mv.hide_pc = false
		mv._people[who.id].visible = true
		for c in [["someone", [1, 2]], ["the player", [3, 2]]]:
			var q := at + Vector2i(int(c[1][0]), int(c[1][1]))
			var o := _changed(inside, gone, q, RAILS)
			var s := _changed(inside, gone, q, range(0, 5))
			check("%s: the front rail is over %s in the pen" % [season[0], c[0]], int(o[0]) <= 4 and int(s[0]) >= 6, "%d of %d of the rail's pixels, %d above it" % [o[0], o[1], s[0]])
		_sprites_shown(beasts, true)
	await _cart_before(w, defs, mv, pc)
	if mv.get("pen_orders") != null:   # a full pen, standing still
		for i in 40:
			Livestock.keep(w, defs, "hen", "homestead", at + Vector2i(i % 3, 1 + i % 2), 1)
		pc.pos = at + Vector2i(4, 5)
		await _frames(30)
		var was: int = mv.pen_orders
		await _frames(60)
		check("a herd standing still costs nothing", mv.pen_orders == was, "%d looks at the order in 60 frames" % (mv.pen_orders - was))
		beasts[0].pos = at + Vector2i(0, 3)
		await _frames(5)
		check("one that gets out is in front again", mv.pen_orders == was + 1 and mv._people[beasts[0].id].get_index() > mv._pen_fronts.get_index(), "%d looks" % (mv.pen_orders - was))
	else:
		check("a herd standing still costs nothing", false, "no fronts")
	print("ALL PASS" if failed == 0 else "FAILED %d" % failed)
	quit(0 if failed == 0 else 1)
