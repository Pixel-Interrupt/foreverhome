extends "res://tools/ui_mercantile130_check.gd"
## 1.5 on the real screen (411 x 888): the oxcart (hitched, driven, and left, in Do and on the map;
## its hold on the trade sheet) and how long each village is from yours on News → Prices.
##   xvfb-run -a godot-4.8 --path game --rendering-driver opengl3 --resolution 411x888 --fixed-fps 60 \
##       --script res://tools/ui_oxcart150_check.gd -- --world-dir /abs/dir --no-new-world [--shots DIR]

const Rafts := preload("res://sim/systems/rafts.gd")
const Cart := preload("res://sim/systems/oxcarts.gd")
const Animals := preload("res://sim/systems/animals.gd")
const Pathing := preload("res://sim/systems/pathing.gd")
const Ways := preload("res://sim/systems/ways.gd")
const Social := preload("res://sim/systems/social.gd")
const TileArt := preload("res://view/tile_art.gd")
const NewsText := preload("res://view/news_text.gd")


func _buttons() -> Array:
	return m.sheet.find_children("*", "Button", true, false).filter(func(b): return b.is_visible_in_tree()).map(func(b): return b.text)


func _run() -> void:
	await _frames(30)
	if is_instance_valid(m.title):
		m.title.queue_free()
	await _frames(60)
	if m.season_card.visible:
		m.season_card.hide()
	m.sheet.close()
	var w = m.world
	var pc = w.pc_entity()
	var home: Rect2i = Places.home_area(w, pc)
	var at := Vector2i(-1, -1)
	for r in range(2, 40):
		for y in range(home.position.y - r, home.end.y + r):
			for x in range(home.position.x - r, home.end.x + r):
				if at.x < 0 and _clear(w, Vector2i(x, y)):
					at = Vector2i(x, y)
		if at.x >= 0:
			break
	var key: String = Pathing.key_of(w.map)
	var road := []
	for dx in range(-1, 9):
		road.append(at + Vector2i(dx, 0))
	for p in road:
		w.map.set_terrain(p, "path")
	Pathing.patch_tiles(w.map, road, key)
	pc.action = null
	pc.pos = at
	var s: Dictionary = w.add_structure(m.defs, "oxcart", at + Vector2i(1, 0))
	s["owner"] = Rafts.home_of(w, pc)
	Inventory.add(s.storage, "barley", 120)
	w.ledger_change("barley", 120)
	m._open_do()
	await _frames(3)
	var hitch := _button("Hitch a cow")
	check("with no cow, she can't be hitched", hitch == null or hitch.disabled, str(_buttons()))
	check("and doesn't offer to climb up", _button("Drive the oxcart") == null, str(_buttons()))
	m.sheet.close()
	var cow = Animals.spawn_at(w, m.defs, "cow", at + Vector2i(1, 1))
	cow.owner = int(w.place_ids[Places.home_id(w, pc)])
	cow.persistent = true
	cow.hostile = false
	cow.name = "Cow"
	cow.needs["food"] = 100.0
	cow.tier = 1
	m._open_do()
	await _shot("1_hitch")
	hitch = _button("Hitch a cow")
	check("with a cow by it, she can be hitched", hitch != null and not hitch.disabled, str(_buttons()))
	if hitch != null:
		hitch.pressed.emit()
	await _frames(5)
	m.sheet.close()
	await _shot("2_hitched")
	m._open_do()
	await _shot("3_board")
	var dog = Animals.spawn_at(w, m.defs, "dog", at + Vector2i(0, 1))
	dog.persistent = true
	dog.hostile = false
	dog.tier = 1
	Social.form(w, "companion", dog.id, pc.id)
	var up := _button("Drive the oxcart")
	check("then Do offers to climb up", up != null and not up.disabled, str(_buttons()))
	if up != null:
		up.pressed.emit()
	await _frames(5)
	m.sheet.close()
	check("up on the cart", Rafts.aboard(pc), str(pc.ai.get("raft")))
	await _shot("4_up")
	check("the dog is aboard", Rafts.in_lap(w, dog), "%s tier %d hostile %s fight %s at %s alive %s, bonds %s, me at %s" % [dog.ai, dog.tier, dog.hostile, dog.combat, dog.pos, dog.alive, Social.bonds_of(w, dog.id, "companion"), pc.pos])
	m._on_pad(Vector2i(1, 0))
	var strays_by := 0.0   # 1.5.4 (dog_rides): px the dog is drawn from its seat beside the driver, at worst, on the way
	var pulls_by := 0.0    # ...and the cow from the tile ahead
	for i in 900:
		await process_frame
		if i > 30 and m.map_view._people.has(dog.id):   # (past the cart's turn to the east)
			strays_by = maxf(strays_by, (m.map_view._people[dog.id].position - m.map_view._pc.position - Vector2(m.map_view.SEAT_X, 1.0)).length())
			pulls_by = maxf(pulls_by, (m.map_view._people[cow.id].position - m.map_view._pc.position - Vector2(16, m.map_view.TileArt.CART_LIFT)).length())
		if pc.pos.x >= at.x + 4:
			break
	await _shot("5_driving")
	m._on_pad_released()
	await _frames(30)
	check("the dog sits by the driver all the way", strays_by < 1.0, "%.1f px off" % strays_by)
	check("the cow keeps the tile ahead", pulls_by < 1.0, "%.1f px off" % pulls_by)
	check("the pad drives it", pc.pos.x >= at.x + 4 and cow.pos == pc.pos, "at %s from %s" % [pc.pos, at])
	m._open_do()
	await _shot("6_do_aboard")
	m.sheet.close()
	m._open_pack()
	await _shot("7_pack")
	m.sheet.close()
	var who = null
	for e in w.living_people():
		if who == null and e.kind == "person" and e.id != pc.id and e.pos != null:
			who = e
	who.pos = pc.pos + Vector2i(0, 1)
	who.tier = 1
	who.action = null
	m._open_trade(who)
	await _frames(3)
	check("the trade sheet offers what's in the cart", _texts(m.sheet).contains("Barley ×120"), _texts(m.sheet).left(600))
	check("and puts it back", Inventory.count(s.storage if w.structures.has(s) else pc.ai.raft.storage, "barley") == 120 and Inventory.count(pc.inventory, "barley") < 100, "")
	await _shot("8_trade")
	m.sheet.close()
	m._on_pad(Vector2i(0, -1))
	for i in 500:
		await process_frame
		if pc.pos.y < who.pos.y - 2:
			break
	await _shot("9_north")
	var on_back: Array = pc.inventory.duplicate(true)
	Inventory.add(pc.inventory, "sumpter_pack", 1)
	Inventory.add(pc.inventory, "stone", 12)
	check("a loaded sumpter pack slows a walker, and the line says nothing of it aboard", Inventory.pace_mult(m.defs, pc) > 1.005 and m._cart_status(pc) == "", m._cart_status(pc))
	pc.inventory = on_back
	check("the cow goes up the screen with her back to us", _cow_is(m, cow, "back"), "")
	m._on_pad_released()
	await _frames(30)
	m._open_do()
	var off := _button("Step off")
	check("Do offers to step off", off != null and not off.disabled, str(_buttons()))
	if off != null:
		off.pressed.emit()
	await _frames(5)
	m.sheet.close()
	check("the cart is left with the cow in it", not Rafts.aboard(pc) and Cart.cart_of(w, cow).size() > 0, "")
	await _shot("10_left")
	# 1.5.4 (cart_tab): a storehouse beside the parked cart: Pack, Cart, Storage, Village
	var fp: Array = m.defs.get_def("structures", "storehouse").footprint
	var cart_at := Cart.at(Cart.cart_of(w, cow)[0])
	pc.pos = cart_at + Vector2i(1, 0)
	var house: Dictionary = w.add_structure(m.defs, "storehouse", pc.pos + Vector2i(1, 1 - int(fp[1])))
	Inventory.add(house.storage, "stone", 30)
	w.ledger_change("stone", 30)
	m.map_view.refresh()
	m._pack_tab = "pack"
	m._open_pack()
	await _shot("12_pack_by_store")
	m._pack_tab = "cart"
	m._open_pack()
	await _shot("13_cart_tab")
	var cart_said := _texts(m.sheet)
	check("the Cart tab shows the hold", cart_said.contains("Barley ×120") and cart_said.contains("In the cart"), cart_said.left(500))
	# 1.6 (cart_take_all; the designer: "The oxcart sheet needs a "Take all" button")
	var held: Array = Cart.cart_of(w, cow)[0].storage
	var kept: Array = held.duplicate(true)
	var pack: Array = pc.inventory.duplicate(true)
	held.clear()
	Inventory.add(held, "barley", 3)
	Inventory.add(held, "stone", 1)
	m._open_pack()
	await _frames(3)
	check("the Cart tab has Take all, ×4", _button("Take all") != null and int(_button("Take all").get_meta("take_all", 0)) == 4, _texts(m.sheet).left(300))
	await _shot("13_cart_take_all")
	var had := [Inventory.count(pc.inventory, "barley"), Inventory.count(pc.inventory, "stone")]
	_button("Take all").pressed.emit()
	await _frames(3)
	check("and it empties the cart into the pack", held.is_empty() and Inventory.count(pc.inventory, "barley") == had[0] + 3 and Inventory.count(pc.inventory, "stone") == had[1] + 1, str(held))
	held.append_array(kept)
	pc.inventory = pack
	m._pack_tab = "store"
	m._open_pack()
	await _shot("14_store_tab")
	check("Storage is the storehouse", m.sheet._title.text.to_lower().contains("storehouse") and _texts(m.sheet).contains("Stone ×30"), m.sheet._title.text)
	m._open_quantity("stone", 30, "Take", 0, 30)
	await _frames(3)
	_button("Take").pressed.emit()
	await _frames(3)
	var carried: int = Inventory.count(pc.inventory, "stone")
	m._pack_tab = "cart"
	m._open_pack()
	m._open_quantity("stone", carried, "Load", 0, -1, Cart.cart_of(w, cow)[0])
	await _frames(3)
	_button("Load").pressed.emit()
	await _frames(3)
	check("out of the store and into the cart from one spot", carried > 0 and Inventory.count(Cart.cart_of(w, cow)[0].storage, "stone") == carried, "%d carried, %d in the cart" % [carried, Inventory.count(Cart.cart_of(w, cow)[0].storage, "stone")])
	# 1.6 (cart_beside): from the back end of the wagon, two tiles from the driver's seat
	var stood: Vector2i = pc.pos
	pc.pos = cart_at - Rafts.face_of(Cart.cart_of(w, cow)[0]) * 2
	Inventory.add(pc.inventory, "stone", 1)
	w.ledger_change("stone", 1)
	m._pack_tab = "cart"
	m._open_pack()
	await _frames(3)
	await _shot("14b_cart_from_behind")
	check("the Cart tab from behind the wagon", _texts(m.sheet).contains("In the cart"), _texts(m.sheet).left(300))
	m._open_quantity("stone", 1, "Load", 0, -1, Cart.cart_of(w, cow)[0])
	await _frames(3)
	_button("Load").pressed.emit()
	await _frames(3)
	check("and it loads", Inventory.count(Cart.cart_of(w, cow)[0].storage, "stone") == carried + 1, "%d" % Inventory.count(Cart.cart_of(w, cow)[0].storage, "stone"))
	pc.pos = stood
	m._pack_tab = "pack"
	m.sheet.close()
	# 1.5.4 (lost_animals_told)
	var since: int = w.time
	w.record("strayed", [999999], {"animal": "cow", "place": Places.home_id(w, pc)}, true)
	var night: Array = m._lost_in_the_night(since)
	check("lost_in_the_night_is_told_on_waking", night.size() == 1 and String(night[0]).contains("cow") and String(night[0]).contains("lost"), str(night))
	for f in [Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1), Vector2i(1, 0)]:
		var parked: Dictionary = Cart.cart_of(w, cow)[0]
		w.structures.erase(parked)   # (as one stepped down from: put back facing the way it went)
		w.index_structures(m.defs)
		m.map_view.refresh()
		await _frames(3)
		parked["face"] = [f.x, f.y]
		w.structures.append(parked)
		w.index_structures(m.defs)
		m.map_view.refresh()
		check("parked %s, the cow stands the way the cart does" % f, _cow_is(m, cow, "front" if f.y > 0 else ("back" if f.y < 0 else "")), "")
		await _shot("15_parked_%s" % {Vector2i(-1, 0): "west", Vector2i(0, 1): "south", Vector2i(0, -1): "north", Vector2i(1, 0): "east"}[f])
	# 1.5.4 (sell_from_cart): by another village's stall, the cart's goods are on the keeper's list
	var there := ""
	for g in w.map.places:
		if there == "" and String(g.id) != Places.home_id(w, pc) and not Raids.members(w, String(g.id)).is_empty():
			there = String(g.id)
	var stall = _stall_in(w, m.defs, there)
	var hold: Dictionary = Cart.cart_of(w, cow)[0]
	pc.pos = Vector2i(int(stall.pos[0]), int(stall.pos[1])) + Vector2i(-1, 0)
	hold["pos"] = [pc.pos.x - 2, pc.pos.y]
	w.index_structures(m.defs)
	Inventory.add(hold.storage, "stone_axe", 3)
	w.ledger_change("stone_axe", 3)
	var before := str(pc.inventory)
	m._open_leave(there)
	await _shot("16_leave_from_cart")
	check("the keeper's list has what is in the cart", _texts(m.sheet).to_lower().contains("stone axe ×3"), _texts(m.sheet).left(500))
	check("and looking moved nothing", str(pc.inventory) == before, "")
	m.sheet.close()
	for p in Ways.wanted(w):
		Ways.measure(w, m.defs, p[2], p[3])
	var home_id: String = Places.home_id(w, pc)
	var told := 0
	for g in w.map.places:
		if String(g.id) != home_id and told < 6 and not Raids.members(w, String(g.id)).is_empty():
			News.learn(w, pc, {"k": "prices", "p": String(g.id), "t": w.time, "w": {"iron": 20 + 30 * told, "barley": 9}, "f": 10})
			told += 1
	m._open_news("prices")
	await _frames(8)
	check("and says whose village the way is from", _texts(m.sheet).contains("From %s |" % NewsText.place(w, home_id)), _texts(m.sheet).left(900))
	check("the Prices tab says how long the way is", RegEx.create_from_string("\\| [\\d.]+ h \\|").search(_texts(m.sheet)) != null, _texts(m.sheet).left(900))
	await _shot("11_prices")
	print("ALL PASS" if failed == 0 else "FAILED %d" % failed)
	quit(0 if failed == 0 else 1)


## 1.5 (cow_up_and_down): whether the cow is drawn from the "front", the "back", or, "", side on.
func _cow_is(m, cow, side: String) -> bool:
	var own := TileArt.animal({"id": "cow" + (":" + side if side != "" else "")}, Color.WHITE)
	return m.map_view._people[cow.id].texture.get_image().get_data() == own.get_image().get_data()


func _clear(w, at: Vector2i) -> bool:
	for dx in range(-2, 10):
		for dy in range(-3, 4):
			var p := at + Vector2i(dx, dy)
			if not w.map.in_bounds(p) or not w.map.ground_walkable(p) or w.map.has_tag(p, "water") or w.structure_at(p) != null or String(w.map.terrain_at(p)) in ["forest", "rubble"]:
				return false
	return true
