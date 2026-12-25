extends SceneTree
## 0.73: what people have on and in hand, drawn on them, on the real screen (view/dress.gd,
## view/gear_art.gd, MapView._dress_sprite; the designer's playtest note: "EQUIPMENT VISUALS on the
## character models (staff in hand, armour, shields; enchanted items glow)"):
##  - the player's sprite changes with what they hold and wear: a spear and a shield, then a staff
##    for a Magic stance (no shield beside it), a quilted jerkin and an iron cap, a cloak
##  - a villager beside them is drawn the same way (parity): a bow for a Ranged stance; asleep,
##    nothing in hand
##  - an enchanted piece glows: its glow's colour on the figure, and a light for map_fx at night
##  - an item with no look gets its layer's fallback; a look with an unknown shape, the layer's own
##  - the figure is made once a look and the dress read only when something it reads moved: frames
##    with nothing changing make nothing and read nothing
##  - the Arena's map draws its fighters dressed too
##   godot --headless --path game --fixed-fps 60 --script res://tools/ui_vis073_check.gd -- --world-dir /abs/dir
## `-- --shots /abs/dir` (under xvfb-run at 411x888, not headless): pictures of the screen.
## Prints PASS/FAIL per step, then "ALL PASS" or "FAILED n".

const Inventory := preload("res://sim/systems/inventory.gd")
const Places := preload("res://sim/systems/places.gd")
const Clock := preload("res://sim/core/clock.gd")
const Dress := preload("res://view/dress.gd")
const GearArt := preload("res://view/gear_art.gd")
const Pictures := preload("res://view/pictures.gd")

var m
var n := 0
var failed := 0
var started := false
var shots := ""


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
	if n > 30000:
		print("FAIL timed out")
		quit(1)
	if m.get_script() == null or m.world == null or m.hud == null or m._booting or n < 5 or started:
		return false
	started = true
	_run()
	return false


func _frames(k: int) -> void:
	for i in k:
		await process_frame


func _shot(name: String) -> void:
	if shots == "":
		return
	await _frames(3)
	root.get_texture().get_image().save_png(shots.path_join(name + ".png"))


func _open(w, at: Vector2i) -> Vector2i:
	var p := at
	for i in 40:
		if w.map.walkable(p) and w.structure_at(p) == null:
			return p
		p += Vector2i(1, 0) if i % 2 == 0 else Vector2i(0, 1)
	return p


func _img(t: Texture2D) -> Image:
	var i := t.get_image()
	i.convert(Image.FORMAT_RGBA8)
	return i


func _same(a: Texture2D, b: Texture2D) -> bool:
	return a == b or _img(a).get_data() == _img(b).get_data()


## How many pixels of a figure are near a colour.
func _near(t: Texture2D, c: Color, tol := 0.12) -> int:
	var img := _img(t)
	var k := 0
	for y in img.get_height():
		for x in img.get_width():
			var p := img.get_pixel(x, y)
			if p.a > 0.3 and absf(p.r - c.r) + absf(p.g - c.g) + absf(p.b - c.b) < tol * 3.0:
				k += 1
	return k


## The glow's edge about an enchanted piece: half-clear pixels in the glow's colour (GearArt._edge).
func _edge(t: Texture2D, glow: Color) -> int:
	var img := _img(t)
	var c := glow.lightened(0.15)
	var k := 0
	for y in img.get_height():
		for x in img.get_width():
			var p := img.get_pixel(x, y)
			if absf(p.a - GearArt.GLOW_EDGE) < 0.05 and absf(p.r - c.r) + absf(p.g - c.g) + absf(p.b - c.b) < 0.06:
				k += 1
	return k


func _give(w, e, items: Array) -> void:
	for s in e.inventory:
		w.ledger_change(String(s.item), -int(s.qty))
	e.inventory.clear()
	for it in items:
		Inventory.add(e.inventory, String(it), 1)
		w.ledger_change(String(it), 1)


func _key(id: int) -> String:
	var d = m.map_view._dress.get(id)
	return String(d[1]) if d != null else "(none)"


func _run() -> void:
	if is_instance_valid(m.title):
		m.title.queue_free()
	await _frames(3)
	var w = m.world
	var defs = m.defs
	var mv = m.map_view
	var pc = w.pc_entity()
	for id in w.entity_ids():
		if id != w.pc:
			w.entities[id].ai["offered_at"] = w.time + 400 * Clock.DAY   # (no offers over the map)
	m.sheet.close()
	if m.season_card.visible:
		m.season_card.hide()
	for nid in defs.ids("needs"):
		pc.needs[nid] = 100.0
	pc.action = null
	pc.ai.erase("hand")
	pc.ai.erase("wear")
	pc.ai.erase("tool")
	var area := Places.area(w, Places.home_id(w, pc))
	pc.pos = _open(w, area.get_center())

	# --- the player: bare, then a spear and a shield
	_give(w, pc, [])
	pc.stance = {"intent": "defensive", "method": "melee"}
	await _frames(8)
	var bare: Texture2D = mv._pc.texture
	check("bare: the figure as it always was", _same(bare, Pictures.figure(w, defs, pc)) and _key(pc.id) == "", _key(pc.id))
	_give(w, pc, ["iron_spear", "shield"])
	await _frames(8)
	var armed: Texture2D = mv._pc.texture
	check("a spear and a shield are drawn: in hand and on the arm", _key(pc.id) == "hand:iron_spear,arm:shield" and armed.get_height() == GearArt.H and not _same(armed, bare), _key(pc.id))
	check("the dressed figure stands where it did (taller, offset raised by half)", is_equal_approx(mv._pc.get_meta("base").y, -3.0 - GearArt.RISE * 0.5), "%s" % mv._pc.get_meta("base"))
	await _shot("vis073_spear_shield")

	# --- a staff, for a Magic stance: both hands, so no shield
	_give(w, pc, ["staff_firebolt", "shield", "quilted_jerkin", "iron_cap"])
	if not "firebolt" in pc.spells:
		pc.spells.append("firebolt")
	pc.stance = {"intent": "aggressive", "method": "magic"}
	await _frames(8)
	check("Magic: the staff in hand and no shield beside it; the jerkin and the cap worn", _key(pc.id) == "hand:staff_firebolt,body:quilted_jerkin,head:iron_cap", _key(pc.id))
	check("...and the figure is a new one", not _same(mv._pc.texture, armed), "")
	var staff_glow := Color(String(defs.get_def("spells", "firebolt").glow))
	check("an imbued staff's stone is in its spell's light", _near(mv._pc.texture, staff_glow.lightened(0.25), 0.1) + _near(mv._pc.texture, staff_glow, 0.1) > 0, "")
	await _shot("vis073_staff")

	# --- a cloak; then the shield enchanted: it glows
	_give(w, pc, ["iron_spear", "shield", "hide_cloak"])
	pc.stance = {"intent": "defensive", "method": "melee"}
	await _frames(8)
	var plain_shield: Texture2D = mv._pc.texture
	check("a cloak is worn on the back", _key(pc.id) == "hand:iron_spear,arm:shield,back:hide_cloak", _key(pc.id))
	var ward := Color(String(defs.get_def("spells", "warding").glow))
	for s in pc.inventory:
		if String(s.item) == "shield":
			s["en"] = {"id": "warding", "until": int(w.time) + 10 * Clock.DAY, "by": pc.id}
	await _frames(8)
	check("enchanted: the shield's part of the key carries its glow", _key(pc.id) == "hand:iron_spear,arm:shield:%s,back:hide_cloak" % ward.to_html(false), _key(pc.id))
	var lit := _edge(mv._pc.texture, ward)
	check("...and the figure shows it: an edge in the glow's colour where it had none", lit >= 4 and _edge(plain_shield, ward) == 0, "%d pixels, %d before" % [lit, _edge(plain_shield, ward)])
	var glows: Array = mv.dress_glows(pc.id)
	check("...and map_fx has its light to draw at night, on the arm", glows.size() == 1 and (glows[0][1] as Color).is_equal_approx(ward) and glows[0][0] == GearArt.anchor("arm"), "%s" % [glows])
	await _shot("vis073_warded_shield")
	# a working that runs out: the glow goes when it does, with nothing else changing (the fingerprint
	# doesn't see the clock under an hour: MapView watches the working's own end)
	for s in pc.inventory:
		if s.has("en"):
			s.en["until"] = int(w.time) + 30
	await _frames(8)
	check("(a working about to run out still glows)", not mv.dress_glows(pc.id).is_empty(), _key(pc.id))
	w.time += 60
	await _frames(8)
	check("the working run out, the glow goes", _key(pc.id) == "hand:iron_spear,arm:shield,back:hide_cloak" and mv.dress_glows(pc.id).is_empty(), _key(pc.id))
	for s in pc.inventory:
		s.erase("en")

	# --- fallbacks
	defs.by_kind["items"]["test_halberd"] = {"id": "test_halberd", "label": "halberd", "weight": 3.0, "tags": ["tool"], "weapon": {"kind": "melee", "damage": "d10", "range": 2, "hands": 2}}
	defs.by_kind["items"]["test_hood"] = {"id": "test_hood", "label": "hood", "weight": 0.5, "tags": ["clothing"], "slot": "head", "properties": {"insulation": 1}}
	defs.by_kind["items"]["test_hat"] = {"id": "test_hat", "label": "hat", "weight": 0.5, "tags": ["clothing"], "slot": "head", "properties": {"insulation": 1},
			"look": {"layer": "head", "shape": "wizard_hat", "colour": "#3a2a6a"}}
	defs._sorted.erase("items")
	var hl: Dictionary = GearArt.look_of(defs, "test_halberd")
	check("no look: a two-handed melee weapon falls back to a great blade in the hand", String(hl.get("layer", "")) == "hand" and String(hl.get("shape", "")) == "greatsword", str(hl))
	var hd: Dictionary = GearArt.look_of(defs, "test_hood")
	check("no look: a head piece falls back to a cap", String(hd.get("layer", "")) == "head" and String(hd.get("shape", "")) == "cap", str(hd))
	var ht: Dictionary = GearArt.look_of(defs, "test_hat")
	check("a shape nobody drew: the layer's own (a cap), in the item's colour", String(ht.get("shape", "")) == "cap" and (ht.colour as Color).is_equal_approx(Color("#3a2a6a")), str(ht))
	var Needs = load("res://sim/systems/needs.gd")
	Needs._clothing_defs = null   # (the clothing list was made before the test pieces)
	_give(w, pc, ["test_halberd", "test_hood"])
	await _frames(8)
	check("...and they are drawn: hand and head", _key(pc.id) == "hand:test_halberd,head:test_hood" and not _same(mv._pc.texture, bare), _key(pc.id))

	# --- a villager beside the player: the same rules (parity)
	var who = null
	for id in w.entity_ids():
		var e = w.entities[id]
		if e.kind == "person" and e.alive and id != w.pc and e.tier == 1 and mv._people.has(id):
			who = e
			break
	check("(a villager on the map)", who != null, "")
	if who != null:
		who.ai["offered_at"] = w.time + 400 * Clock.DAY
		who.action = null
		who.pos = _open(w, pc.pos + Vector2i(2, 0))
		_give(w, who, ["bow", "quilted_jerkin", "felt_boots"])
		who.stance = {"intent": "defensive", "method": "ranged"}
		await _frames(Dress_wait())
		check("a villager with a Ranged stance: the bow in hand, the jerkin and boots on", _key(who.id) == "hand:bow,body:quilted_jerkin,feet:felt_boots" and mv._people[who.id].texture.get_height() == GearArt.H, _key(who.id))
		await _shot("vis073_villager_bow")
		who.action = {"type": "sleep", "until": w.time + 3600}
		await _frames(Dress_wait())
		check("asleep: nothing in hand", _key(who.id) == "body:quilted_jerkin,feet:felt_boots", _key(who.id))
		who.action = null

	# --- the cache: nothing changing, nothing made and nothing read
	await _frames(Dress_wait())
	var made0: int = GearArt.made
	var changes0: int = mv.dress_changes
	var reads0: int = Dress.reads
	var sigs0: int = Dress.sigs
	await _frames(120)
	check("120 frames with nothing changing: no figure made, no sprite redressed", GearArt.made == made0 and mv.dress_changes == changes0, "made %d, changes %d" % [GearArt.made - made0, mv.dress_changes - changes0])
	check("...and no dress read (the fingerprint alone, a few a frame)", Dress.reads == reads0 and Dress.sigs - sigs0 > 0 and Dress.sigs - sigs0 < 120 * (mv._people.size() + 1), "reads %d, sigs %d" % [Dress.reads - reads0, Dress.sigs - sigs0])
	# the same look again comes from the cache
	_give(w, pc, ["iron_spear", "shield"])
	await _frames(8)
	var again_made: int = GearArt.made
	check("a look seen before comes from the cache: the very texture", mv._pc.texture == armed and again_made == made0, "made %d" % (again_made - made0))

	# --- the Arena's map draws its fighters dressed
	m._save_now()
	m.arena.open_setup()
	await _frames(3)
	m.arena.start()
	await _frames(20)
	var a = m.world
	var dressed := 0
	var armed_foes := 0
	for id in a.arena.get("sides", {}).get("foe", []):
		var f = a.entities.get(int(id))
		if f == null or f.kind != "person" or not m.map_view._people.has(int(id)):
			continue
		if not Dress.of(a, defs, f).parts.is_empty():
			armed_foes += 1
			if m.map_view._people[int(id)].texture.get_height() == GearArt.H:
				dressed += 1
	check("the Arena: the band's fighters drawn in their gear", armed_foes > 0 and dressed == armed_foes, "%d of %d" % [dressed, armed_foes])
	check("...and the player in theirs", String(m.map_view._dress.get(a.pc, ["", ""])[1]).contains("hand:iron_spear"), String(m.map_view._dress.get(a.pc, ["", "-"])[1]))
	await _shot("vis073_arena")
	m.arena.leave()
	await _frames(3)
	print("ALL PASS" if failed == 0 else "FAILED %d" % failed)
	quit(0 if failed == 0 else 1)


func Dress_wait() -> int:   # (a villager is looked at every DRESS_EVERY frames)
	return m.map_view.DRESS_EVERY + 4
