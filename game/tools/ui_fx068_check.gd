extends SceneTree
## 0.68: spells and enchantments glow (view/map_fx.gd; playtest: "Spell effects should glow so they
## look cool at night. Firebolts should leave a trail of embers, tend should glow green, etc. Make
## that apply for enchantments like quicken and keep as well"). On the real screen, at the dead of a
## summer night with time stopped: every spell has a glow colour in its data; each effect is drawn
## and lights the dark about it (the mean brightness of the screen about the player against the
## same night with nothing cast): a firebolt in flight and the embers it leaves, a frost shard's
## icy trail, a thunderbolt's flash, a stone fist; mend, knit, the rite (and its channel), ward,
## hearthglow, glimmer, calm, Keep on the pack and on a store, quicken (the burst and the field's
## glow after), the three auras held, a dark drain and a thrall raised, and the enchantments carried
## (Flame edge, Warding, Warmth-weave, Tireless). The cost: drawing it all stays cheap (`fx glow`).
##   xvfb-run -a godot --path game --rendering-driver opengl3 --resolution 411x888 --fixed-fps 60 \
##       --script res://tools/ui_fx068_check.gd -- --world-dir /abs/dir --no-new-world --no-title --shots /abs/build/logs/fx068
## Headless it runs the drawing without pictures (the brightness checks need a display: skipped).
## Prints PASS/FAIL per step, then "ALL PASS" or "FAILED n".

const Clock := preload("res://sim/core/clock.gd")
const Inventory := preload("res://sim/systems/inventory.gd")
const Farming := preload("res://sim/systems/farming.gd")
const Places := preload("res://sim/systems/places.gd")
const Prof := preload("res://sim/core/prof.gd")

var m
var n := 0
var failed := 0
var started := false
var shots := ""
var lit := true    # a display to read pixels from
var others := []   # two housemates (or anyone) stood beside the player


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var i := args.find("--shots")
	if i >= 0 and i + 1 < args.size():
		shots = String(args[i + 1])
		DirAccess.make_dir_recursive_absolute(shots)
	lit = DisplayServer.get_name() != "headless"
	m = load("res://view/main.tscn").instantiate()
	root.add_child(m)


func check(name: String, ok: bool, why := "") -> void:
	print(("PASS " if ok else "FAIL ") + name + ("" if ok else ": " + why))
	if not ok:
		failed += 1


func _process(_delta: float) -> bool:
	n += 1
	if n > 100000:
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


func _shot(name: String) -> void:
	if shots == "" or not lit:
		return
	root.get_texture().get_image().save_png(shots.path_join(name + ".png"))


## Pixels in a box about the player lit by the effect: brighter by LIFT than the bare night's picture
## (`bare`, taken at the start with nothing cast: time stands still, so only the effects differ).
const LIFT := 0.04
var bare: Image = null

func _lit(r := 80) -> int:
	if not lit or bare == null:
		return 0
	var img: Image = root.get_texture().get_image()
	var at: Vector2 = m.map_view.get_global_transform_with_canvas() * m.map_view.pc_screen_pos()
	var cnt := 0
	for y in range(maxi(0, int(at.y) - r), mini(img.get_height(), int(at.y) + r)):
		for x in range(maxi(0, int(at.x) - r), mini(img.get_width(), int(at.x) + r)):
			if img.get_pixel(x, y).get_luminance() > bare.get_pixel(x, y).get_luminance() + LIFT:
				cnt += 1
	return cnt


## At least `least` pixels about the player lit by it (on a display).
func _glows(name: String, least := 20, r := 80) -> void:
	if not lit:
		return
	var c := _lit(r)
	check(name + " lights the night", c >= least, "%d pixels brighter than the bare night" % c)


func _clear(w) -> void:
	var pc = w.pc_entity()
	for e in [pc] + others:
		e.glow = {}
		e.ai.erase("ward")
		e.ai.erase("aura")
		e.ai.erase("light")
		e.keep_until = 0
		e.inventory = e.inventory.filter(func(st): return not st.has("en"))
	pc.action = null
	for s in w.structures:
		s.erase("keep_until")


func _run() -> void:
	var w = m.world
	var defs = m.defs
	var pc = w.pc_entity()
	m._stop_time()
	# every spell has its glow in the data
	var none := []
	for sid in defs.ids("spells"):
		if not defs.get_def("spells", sid).has("glow"):
			none.append(sid)
	check("every spell has a glow colour in its data", none.is_empty(), "%s" % [none])
	# the dead of an autumn night, fair (no fireflies), out on open ground away from any fire
	w.time = (int(defs.config.calendar.season_days) * 6 + 4) * Clock.DAY + 23 * Clock.HOUR
	w.weather = {"day": Clock.day(w.time), "offset": 0.0, "sky": "fair"}
	m._season_seen = "autumn"
	pc.pos = _dark_spot(w, defs, pc.pos)
	m._season_due = ""
	for id in w.entity_ids():
		w.entities[id].ai["offered_at"] = w.time + 10 * Clock.DAY
	# two others beside the player, on open ground
	for e in w.living_people():
		if e.id != pc.id and e.kind == "person" and others.size() < 3:
			others.append(e)
	var spots := [Vector2i(4, 0), Vector2i(-4, 1), Vector2i(0, -4)]
	for i in others.size():
		others[i].pos = pc.pos + spots[i]
		others[i].action = null
	m.map_view.refresh()
	await _frames(40)
	if lit:
		bare = root.get_texture().get_image()
	_shot("00_night_bare")
	var night := 0.0
	if lit:
		var k := 0
		for y in range(bare.get_height() / 5, bare.get_height() * 3 / 5, 8):   # (the map, between the top bar and the buttons)
			for x in range(0, bare.get_width(), 8):
				night += bare.get_pixel(x, y).get_luminance()
				k += 1
		night /= float(maxi(1, k))
	check("it is night on the screen", not lit or night < 0.35, "%.3f" % night)
	var target = others[0] if not others.is_empty() else pc
	# bolts: in flight with the trail behind, then landed
	for sp in ["firebolt", "frost_shard", "thunderbolt", "stone_fist"]:
		m.map_view.spell_burst(target.id, sp, pc.id)
		await _frames(7 if sp == "thunderbolt" else 12)
		_shot("bolt_%s_flight" % sp)
		if sp != "stone_fist":
			_glows("%s in flight" % sp, 12, 150)
		await _frames(14)
		_shot("bolt_%s_landed" % sp)
		await _frames(90)
	check("a bolt's flight is drawn and gone", m.map_view._fx._flights.is_empty(), "%d left" % m.map_view._fx._flights.size())
	# bursts on the player
	for sp in ["mend", "knit", "tend_land", "calm", "quicken", "keep", "far_sight", "dispel", "raise_thrall"]:
		m.map_view.spell_burst(pc.id, sp, pc.id)
		await _frames(18)
		_shot("burst_%s" % sp)
		_glows("%s's burst" % sp, 30)
		await _frames(90)
	# a dark drain: someone else pays for the caster's mend
	if not others.is_empty():
		m.map_view.spell_burst(pc.id, "mend", pc.id, others[1].id if others.size() > 1 else others[0].id)
		await _frames(24)
		_shot("dark_drain")
		await _frames(100)
	# lasting: hearthglow, ward, glimmer, Keep on the pack, the rite's channel
	pc.glow = {"spell": "hearthglow", "until": w.time + 4 * Clock.HOUR}
	await _frames(20)
	_shot("held_hearthglow")
	_glows("hearthglow held", 200)
	_clear(w)
	pc.ai["ward"] = {"until": w.time + 4 * Clock.HOUR}
	await _frames(20)
	_shot("held_ward")
	_glows("ward held")
	_clear(w)
	pc.ai["light"] = {"item": "", "spell": "glimmer", "radius": 6, "until": w.time + 4 * Clock.HOUR}
	await _frames(20)
	_shot("held_glimmer")
	_glows("glimmer held")
	_clear(w)
	pc.keep_until = w.time + 4 * Clock.HOUR
	await _frames(20)
	_shot("held_keep_pack")
	_glows("Keep on the pack", 10)
	_clear(w)
	pc.action = {"type": "channel", "spell": "tend_land", "since": w.time - 30 * Clock.MINUTE, "until": w.time + 30 * Clock.MINUTE}
	await _frames(20)
	_shot("held_rite_channel")
	_glows("the rite's channel", 100)
	_clear(w)
	# Keep on a store beside the player
	var store = null
	var best := 1e9
	for s in w.structures:
		var d: float = Vector2(int(s.pos[0]), int(s.pos[1])).distance_to(Vector2(pc.pos))
		if Places.is_store(defs, s) and d < best:
			store = s
			best = d
	if store != null:   # (the player stood beside it a moment, for the picture: the dark spot has none)
		var was: Vector2i = pc.pos
		pc.pos = Vector2i(int(store.pos[0]), int(store.pos[1])) + Vector2i(-1, 1)
		m.map_view.refresh()
		store["keep_until"] = w.time + 4 * Clock.HOUR
		await _frames(30)
		_shot("held_keep_store")
		check("a kept store is drawn glowing", m.map_view._fx._glow != null)
		_clear(w)
		pc.pos = was
		m.map_view.refresh()
		await _frames(30)
	# auras held by the three beside the player
	var auras := ["bulwark", "steadfast", "dread"]
	for i in mini(others.size(), 3):
		others[i].ai["aura"] = {"spell": auras[i], "since": w.time, "h": 0}
	await _frames(20)
	_shot("held_auras")
	_glows("three auras held", 40, 170)
	_clear(w)
	# enchantments carried: two on the player, two on another
	var until: int = w.time + 3 * Clock.DAY
	Inventory.add(pc.inventory, "spear", 1, 0.0, 0, {"id": "flame_edge", "until": until})
	Inventory.add(pc.inventory, "hide_cloak", 1, 0.0, 0, {"id": "warding", "until": until})
	if not others.is_empty():
		Inventory.add(others[0].inventory, "hide_cloak", 1, 0.0, 0, {"id": "warmth_weave", "until": until})
		Inventory.add(others[0].inventory, "axe", 1, 0.0, 0, {"id": "tireless", "until": until})
	await _frames(40)
	_shot("held_enchantments")
	check("an enchanted thing carried is seen", m.map_view._fx._enchanted(pc).size() == 2, "%s" % [m.map_view._fx._enchanted(pc)])
	# (a glint twinkles on its own beat and is dark part of the time: the brightest of a few looks)
	if lit:
		var brightest := 0
		for i in 8:
			brightest = maxi(brightest, _lit(80))
			await _frames(4)
		check("enchantments carried lights the night", brightest >= 4, "%d pixels brighter than the bare night, at best of 8 looks" % brightest)
	_clear(w)
	# a quickened field: its burst, then the glow it keeps while the crop stands
	var field := _field_near(w, defs, pc)
	if field.is_empty():
		check("a field to quicken", false, "no room near the player")
	else:
		Farming._sow(w, pc, field, "barley")
		field.crop["quickened"] = 1
		m.map_view.draw_built()
		m.map_view.quicken_fx(int(field.id))
		await _frames(30)
		_shot("quicken_burst")
		await _frames(260)
		w.time += 2 * Clock.MINUTE   # (the marks are read once a game minute)
		await _frames(20)
		_shot("quicken_field_after")
		var marks: Array = m.map_view._fx._crop_marks()
		check("a quickened field keeps a glow while its crop stands", marks.any(func(k): return k.size() > 4 and bool(k[4])), "%s" % [marks])
	# the cost: the glow layer's own drawing (`fx glow`, the CPU's part: the commands made), with
	# nothing cast; as in a fight (a bolt a second, a ward, an aura held); and everything at once
	_clear(w)
	print("  fx glow, nothing cast: %.3f ms a frame" % await _glow_ms(60, func(): pass))
	pc.ai["ward"] = {"until": w.time + 4 * Clock.HOUR}
	if not others.is_empty():
		others[0].ai["aura"] = {"spell": "bulwark", "since": w.time, "h": 0}
	print("  fx glow, a fight's worth: %.3f ms a frame" % await _glow_ms(120, func():
		if Engine.get_process_frames() % 60 == 0:
			m.map_view.spell_burst(target.id, "firebolt", pc.id)))
	_clear(w)
	pc.glow = {"spell": "hearthglow", "until": w.time + 4 * Clock.HOUR}
	pc.ai["ward"] = {"until": w.time + 4 * Clock.HOUR}
	Inventory.add(pc.inventory, "spear", 1, 0.0, 0, {"id": "flame_edge", "until": until})
	for i in mini(others.size(), 3):
		others[i].ai["aura"] = {"spell": auras[i], "since": w.time, "h": 0}
	var glow_ms: float = await _glow_ms(120, func():
		if Engine.get_process_frames() % 4 == 0:
			m.map_view.spell_burst(target.id, "firebolt", pc.id))
	_shot("everything_at_once")
	print("  fx glow, everything at once (a bolt every 4 frames, a hearthglow, a ward, an enchantment, three auras): %.3f ms a frame" % glow_ms)
	check("bursts and flights are capped", m.map_view._fx._bursts.size() <= m.map_view._fx.MAX_FX and m.map_view._fx._flights.size() <= m.map_view._fx.MAX_FX)
	_clear(w)
	print("ALL PASS" if failed == 0 else "FAILED %d" % failed)
	quit(0 if failed == 0 else 1)


## Open walkable ground near `from` with no fire within 16 tiles and room about it (or `from`).
func _dark_spot(w, defs, from: Vector2i) -> Vector2i:
	var fires := []
	for s in w.structures:
		if defs.get_def("structures", String(s.type)).has("burns"):
			fires.append(Vector2i(int(s.pos[0]), int(s.pos[1])))
	for r in range(0, 60):
		for dy in range(-r, r + 1):
			for dx in range(-r, r + 1):
				if maxi(absi(dx), absi(dy)) != r:
					continue
				var p := from + Vector2i(dx, dy)
				if not w.map.in_bounds(p) or not w.map.terrain_at(p) in ["grass", "meadow"] or w.structure_at(p) != null:
					continue
				if fires.any(func(f): return maxi(absi(f.x - p.x), absi(f.y - p.y)) < 16):
					continue
				var room := true
				for q in [Vector2i(4, 0), Vector2i(-4, 1), Vector2i(0, -4), Vector2i(0, 6)]:
					if not w.map.walkable(p + q) or w.structure_at(p + q) != null:
						room = false
				if room:
					return p
	return from


## The glow layer's drawing over `frames` frames, `each` called every frame: the mean ms a frame.
func _glow_ms(frames: int, each: Callable) -> float:
	Prof.on = true
	Prof.acc = {}
	Prof.calls = {}
	for k in frames:
		each.call()
		await process_frame
	Prof.on = false
	return float(Prof.acc.get("fx glow", 0)) / 1000.0 / maxf(1.0, float(Prof.calls.get("fx glow", 0)))


## A field set down beside the player on open ground (or {}).
func _field_near(w, defs, pc) -> Dictionary:
	var fp: Array = defs.get_def("structures", "field").footprint
	for r in range(3, 14):
		for dy in range(-r, r + 1):
			for dx in range(-r, r + 1):
				if maxi(absi(dx), absi(dy)) != r:
					continue
				var p: Vector2i = pc.pos + Vector2i(dx, dy)
				var ok := true
				for yy in int(fp[1]):
					for xx in int(fp[0]):
						var q := p + Vector2i(xx, yy)
						if not w.map.in_bounds(q) or not w.map.terrain_at(q) in ["grass", "meadow"] or w.structure_at(q) != null or q == pc.pos:
							ok = false
				if ok:
					return w.add_structure(defs, "field", p)
	return {}
