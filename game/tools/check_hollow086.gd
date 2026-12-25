extends SceneTree
## 0.86 "Hollow" (sim/systems/hollow.gd): hollow magic's taint on the land, the descent, the
## willing and the unwilling, the tithe, ash crops, and the art's new name on the screen.
##  - taint builds (a cast drawn from someone else, a raising, a thrall's day) and fades over years;
##    an ordinary cast leaves none; its effects scale (yields, blight, the view's band);
##  - an unaccepting person is pushed out of hollowed land; an accepting one is not;
##  - acceptance spreads by regard: someone who thinks well of one come round comes round too;
##    someone who doesn't, doesn't;
##  - the tithe spreads the cost: a cast drawn from one of the willing, with others willing at
##    home, takes a little rest from each, nothing is "drained", nobody witnesses a crime;
##  - ash crops are refused, and stand still, outside hollowed ground; grow in it; leave seed;
##  - the view's grey follows how near the player is to tainted land: full inside it and at its
##    edge, about half way at half the fade, none beyond it;
##  - the rename leaves nothing player-facing saying "dark art" / "dark magic" (Help, events,
##    covenants, Talk's offers, the data's labels);
##  - an older world loads and runs exactly as before (no rng draws where nothing is hollow).
## tests/test_hollow086.py runs it. Prints PASS/FAIL per scenario, then "ALL PASS" or "FAILED n".
##   godot --headless --path game --script res://tools/check_hollow086.gd [-- [--only] <name> ...]

const Defs := preload("res://sim/defs/defs.gd")
const World := preload("res://sim/state/world.gd")
const Clock := preload("res://sim/core/clock.gd")
const Sim := preload("res://sim/sim.gd")
const Hollow := preload("res://sim/systems/hollow.gd")
const Magic := preload("res://sim/systems/magic.gd")
const Moving := preload("res://sim/systems/moving.gd")
const Places := preload("res://sim/systems/places.gd")
const Social := preload("res://sim/systems/social.gd")
const Farming := preload("res://sim/systems/farming.gd")
const Soil := preload("res://sim/systems/soil.gd")
const Strain := preload("res://sim/systems/strain.gd")
const Covenant := preload("res://sim/systems/covenant.gd")
const Tutor := preload("res://sim/systems/tutor.gd")
const Far := preload("res://sim/systems/far.gd")
const Codec := preload("res://sim/save/codec.gd")
const Store := preload("res://sim/save/store.gd")
const Invariants := preload("res://sim/systems/invariants.gd")
const EventText := preload("res://view/event_text.gd")
const Help := preload("res://view/help.gd")
const TileArt := preload("res://view/tile_art.gd")
const UTC := "2026-12-12T00:00:00Z"

## Player-facing words that must not survive the rename.
const OLD := ["dark art", "dark magic", "dark path", "darker way", "dark caster", "dark spell", "works dark", "work dark"]

var defs: Defs


func _initialize() -> void:
	defs = Defs.new()
	if not defs.load_dir("res://data"):
		print("data errors:\n" + "\n".join(defs.errors))
		quit(1)
		return
	var failed := 0
	var only := Array(OS.get_cmdline_user_args()).filter(func(a): return a != "--only")
	for name in ["taint_builds_and_fades", "the_unwilling_leave_the_willing_stay", "acceptance_spreads_by_regard",
			"the_tithe_spreads_the_cost", "ash_crops_grow_only_in_taint", "the_grey_creeps_in_near_tainted_land", "a_change_of_grey_only_regreys", "nothing_on_screen_says_dark",
			"an_older_world_runs_as_before"]:
		if only.size() > 0 and not name in only:
			continue
		var t0 := Time.get_ticks_msec()
		var msg: String = call(name)
		print(("PASS " if msg == "" else "FAIL ") + name + " (%.1f s)" % ((Time.get_ticks_msec() - t0) / 1000.0) + ("" if msg == "" else ": " + msg))
		if msg != "":
			failed += 1
	print("ALL PASS" if failed == 0 else "FAILED %d" % failed)
	quit(0 if failed == 0 else 1)


# --- helpers --------------------------------------------------------------------------------------

func _world(p_seed := 7) -> World:
	var w := World.new()
	w.found(defs, p_seed, UTC)
	w._defs = defs
	w.checks = true
	Far.ensure(w, defs)
	for id in w.entity_ids():
		w.entities[id].ai["offered_at"] = 1 << 40
	Sim.run(w, defs, 60)
	return w


func _folk(w: World, place: String) -> Array:
	return Places.members(w, place).filter(func(o): return o.kind == "person" and o.alive and o.id != w.pc and not o.ai.has("undead"))


func _set_regard(w: World, a: int, b: int, to: float) -> void:
	Social.shift(w, a, b, to - Social.opinion(w, a, b))


func _cfg() -> Dictionary:
	return defs.config.hollow


# --- scenarios ------------------------------------------------------------------------------------

func taint_builds_and_fades() -> String:
	var w := _world()
	var pc = w.pc_entity()
	var home := String(Places.home_id(w, pc))
	if Hollow.any(w) or Hollow.active(w):
		return "a new world is hollow already"
	var hs := _folk(w, home)
	if hs.is_empty():
		return "nobody at home to draw on"
	# an ordinary cast leaves no taint
	pc.spells = ["hearthglow"]
	Magic.pay(w, defs, pc, "hearthglow", -1)
	if Hollow.taint_of(w, home) > 0.0:
		return "an ordinary cast tainted the land: %s" % Hollow.summary(w, defs)
	# a cast drawn from someone else does, and marks the payer and the caster
	pc.spells = ["dark_art", "hearthglow"]
	var payer = hs[0]
	var place := String(Strain.place_of(w, defs, pc))
	Magic.pay(w, defs, pc, "hearthglow", -1, payer)
	var t1 := Hollow.taint_of(w, place)
	if t1 <= 0.0:
		return "a hollow cast left no taint at %s" % place
	if Hollow.hollow_of(payer) <= 0 or Hollow.hollow_of(pc) <= 0:
		return "the hollow cast marked nobody: payer %d caster %d" % [Hollow.hollow_of(payer), Hollow.hollow_of(pc)]
	# a raising leaves a great deal
	Hollow.on_cast(w, defs, pc, "raise_thrall", 45.0, null, null, [])
	if Hollow.taint_of(w, place) < t1 + float(_cfg().raise_taint):
		return "a raising should leave %s more: %.2f -> %.2f" % [_cfg().raise_taint, t1, Hollow.taint_of(w, place)]
	# a thrall's day, on its master's land
	var before := Hollow.taint_of(w, place)
	Hollow.thrall_day(w, defs, hs[0], pc)
	if Hollow.taint_of(w, place) <= before:
		return "a thrall's day left no taint"
	# full: the effects scale
	Hollow.add(w, defs, place, float(_cfg().full_at) - Hollow.taint_of(w, place))
	if absf(Hollow.sev(w, defs, place) - 1.0) > 0.001:
		return "full taint is severity %.3f" % Hollow.sev(w, defs, place)
	var at: Vector2i = pc.pos
	if absf(Hollow.yield_mult_at(w, defs, at) - (1.0 - float(_cfg().yield_at_full))) > 0.001:
		return "yield at full: %.3f" % Hollow.yield_mult_at(w, defs, at)
	if Hollow.yield_mult_at(w, defs, at, true) != 1.0:
		return "an ash crop felt the lean push"
	if Hollow.band_at(w, defs, at) != 4:
		return "the view's band at full: %d" % Hollow.band_at(w, defs, at)
	var told := w.events.filter(func(ev): return ev.kind == "hollow_land")
	if told.size() != 1:
		return "the land's greying told %d times" % told.size()
	if not w.homestead_history.any(func(ev): return ev.kind == "hollow_land") and place == home:
		return "home's land gone grey isn't in its history"
	# fades: half in half_life_days (less rest_per_day), slowly, and rites don't touch it
	var full := Hollow.taint_of(w, place)
	for i in int(_cfg().half_life_days):
		Hollow.land_day(w, defs)
	var after := Hollow.taint_of(w, place)
	if after > full * 0.5 + 0.01 or after < full * 0.5 - float(_cfg().rest_per_day) * float(_cfg().half_life_days) - 0.01:
		return "after a half-life: %.2f of %.2f" % [after, full]
	for i in 3000:
		Hollow.land_day(w, defs)
	if Hollow.taint_of(w, place) > 0.0:
		return "never fades: %.3f after %d more days" % [Hollow.taint_of(w, place), 3000]
	return ""


func the_unwilling_leave_the_willing_stay() -> String:
	var w := _world(11)
	var home := "homestead"
	var folk := _folk(w, home)
	if folk.is_empty():
		return "nobody at the homestead"
	var e = null
	for o in folk:
		if Moving.better_place(w, defs, o).is_empty():
			e = o
			break
	if e == null:
		return "everyone wants to leave already"
	Hollow.add(w, defs, home, float(_cfg().full_at))
	if Hollow.move_push(w, defs, e, home) <= 0.0:
		return "no push from full taint on someone unaccepting"
	var was: float = float(_cfg().move_push)
	_cfg()["move_push"] = 6.0   # (big enough to beat any home's ties: the mechanism, not the size)
	var b := Moving.better_place(w, defs, e)
	e.ai[Hollow.ACCEPT] = Hollow.MOST
	var stays := Moving.better_place(w, defs, e)
	var push_accepting: float = Hollow.move_push(w, defs, e, home)
	_cfg()["move_push"] = was
	if b.is_empty():
		return "the unwilling %s wasn't pushed to leave grey land" % e.name
	if String(b.why) != "hollow":
		return "they'd leave, but not for the grey: %s" % [b]
	if not stays.is_empty():
		return "one who has come round still wants to leave: %s" % [stays]
	if push_accepting != 0.0:
		return "one come round is still pushed: %.2f" % push_accepting
	# and the words for it
	Moving.move(w, defs, e, String(b.to), "hollow")
	var ev = w.events.filter(func(x): return x.kind == "moved").back()
	if not EventText.told(ev, w, defs).contains("grey"):
		return "moving away from the grey reads: %s" % EventText.told(ev, w, defs)
	return ""


func acceptance_spreads_by_regard() -> String:
	var got := []
	for regard in [50.0, 0.0]:
		var w := _world(5)
		var folk := _folk(w, "brackenford")
		if folk.size() < 2:
			return "Brackenford needs two people"
		var x = folk[0]
		var y = folk[1]
		x.ai[Hollow.ACCEPT] = Hollow.MOST
		Hollow.mark(w, x, 1)   # (anything hollow in the world: the day's work begins)
		y.ai.erase(Hollow.ACCEPT)
		_set_regard(w, y.id, x.id, regard)
		var pc = w.pc_entity()
		for i in 10:
			Hollow.day(w, defs)
		got.append(Hollow.accept_of(y))
		if Hollow.accept_of(pc) != 0:
			return "the player was brought round (they decide for themselves): %d" % Hollow.accept_of(pc)
		if regard > 0.0 and not x.ai.get("news", []).any(func(it): return String(it.k) == Hollow.NEWS):
			return "one come round carries no word of the old ways"
	if int(got[0]) <= 0:
		return "someone who thinks %d of one come round didn't come round at all" % 50
	if int(got[1]) != 0:
		return "someone indifferent came round anyway: %d" % int(got[1])
	return ""


func the_tithe_spreads_the_cost() -> String:
	for willing in [true, false]:
		var w := _world(3)
		var pc = w.pc_entity()
		var home := String(Places.home_id(w, pc))
		var folk := _folk(w, home)
		if folk.size() < 2:
			return "the homestead needs two housemates"
		pc.spells = ["dark_art", "hearthglow"]
		var payer = folk[0]
		for o in folk:
			o.needs["rest"] = 90.0
			o.needs["food"] = 90.0
			if willing:
				o.ai[Hollow.ACCEPT] = Hollow.MOST
		Hollow.mark(w, payer, 1)   # (something hollow in the world, as there always is once anyone has come round)
		var n0: int = w.events.size()
		Magic.pay(w, defs, pc, "hearthglow", -1, payer)
		var evs: Array = w.events.slice(n0)
		var drained := evs.filter(func(ev): return ev.kind == "drained")
		var tithed := evs.filter(func(ev): return ev.kind == "tithed")
		var price := float(defs.get_def("spells", "hearthglow").cast_cost.drain)
		if willing:
			if not drained.is_empty():
				return "a tithe drained someone: %s" % [drained]
			if tithed.size() != 1 or int(tithed[0].data.n) != folk.size():
				return "the tithe should be spread over the %d willing: %s" % [folk.size(), tithed]
			if evs.any(func(ev): return ev.kind == "witnessed_dark"):
				return "a tithe was witnessed as a crime"
			var lost := 0.0
			for o in folk:
				var l := 90.0 - float(o.needs.rest)
				if l <= 0.0 or l >= price * 0.75:
					return "%s gave %.1f rest of a %.0f price" % [o.name, l, price]
				lost += l
				if float(o.needs.food) != 90.0:
					return "%s's food was drained besides" % o.name
			if absf(lost - price) > price * 0.6:
				return "the willing gave %.1f between them for a price of %.0f" % [lost, price]
			var cast = evs.filter(func(ev): return ev.kind == "cast")[0]
			if not EventText.told(cast, w, defs).contains("willing"):
				return "the cast reads: %s" % EventText.told(cast, w, defs)
		else:
			if drained.size() != 1 or float(payer.needs.food) >= 90.0:
				return "an unwilling payer should be drained as ever: %s, food %.1f" % [drained, payer.needs.food]
			if not tithed.is_empty():
				return "a tithe from the unwilling"
	return ""


func ash_crops_grow_only_in_taint() -> String:
	var w := _world(9)
	var pid := "brackenford"
	var fields: Array = Farming.fields_in(w, defs, Places.area(w, pid))
	if fields.is_empty():
		return "Brackenford has no field"
	var f: Dictionary = fields[0]
	f.erase("crop")
	var pos := Vector2i(int(f.pos[0]), int(f.pos[1]))
	if String(Strain.place_at(w, defs, pos)) != pid:
		return "the field isn't in Brackenford's land"
	if Soil.sow_refusal(w, defs, f, "ashroot") == "":
		return "ashroot sown in clean ground"
	if Soil.sow_refusal(w, defs, f, "barley") != "":
		return "barley refused: %s" % Soil.sow_refusal(w, defs, f, "barley")
	Hollow.add(w, defs, pid, float(_cfg().full_at) * 0.6)
	if Soil.sow_refusal(w, defs, f, "ashroot") != "":
		return "ashroot refused in grey ground: %s" % Soil.sow_refusal(w, defs, f, "ashroot")
	var who = _folk(w, pid)[0]
	Farming._sow(w, who, f, "ashroot")
	if not w.events.any(func(ev): return ev.kind == "ash_sown"):
		return "the first ash crop wasn't dated"
	Farming.day(w, defs)
	var p1 := float(Farming.crop_of(f).get("progress", 0.0))
	if p1 <= 0.0 or String(Farming.crop_of(f).get("failed", "")) != "":
		return "an ash crop didn't grow in grey ground: %s" % [Farming.crop_of(f)]
	Hollow.add(w, defs, pid, -Hollow.taint_of(w, pid))   # the land healed
	Farming.day(w, defs)
	if float(Farming.crop_of(f).get("progress", 0.0)) != p1:
		return "an ash crop grew in healed ground"
	# blight passes it by; a barley field in the grey is open to more of it
	var s_ash := {"pos": f.pos, "crop": {"id": "ashroot"}}
	var s_barley := {"pos": f.pos, "crop": {"id": "barley"}}
	Hollow.add(w, defs, pid, float(_cfg().full_at))
	if Hollow.blight_add(w, defs, s_ash) != 0.0 or Hollow.blight_add(w, defs, s_barley) <= 0.0:
		return "blight: ash %.3f barley %.3f" % [Hollow.blight_add(w, defs, s_ash), Hollow.blight_add(w, defs, s_barley)]
	# a dead crop cleared from grey ground leaves ash seed (through the ledger)
	Farming.crop_of(f)["failed"] = "frost"
	var had := 0
	for st in who.inventory:
		if st.item == "ashroot_seed":
			had += int(st.qty)
	var n := Hollow.cleared(w, defs, who, f)
	var now := 0
	for st in who.inventory:
		if st.item == "ashroot_seed":
			now += int(st.qty)
	if n <= 0 or now != had + n:
		return "clearing grey ground left %d seed (pack %d -> %d)" % [n, had, now]
	var bad: PackedStringArray = Invariants.check(w, defs)
	if not bad.is_empty():
		return "invariants: %s" % [bad.slice(0, 3)]
	return ""


## The atlas's grey is drawn over the season's image, kept: a change of band is a cheap pass, and
## what it shows is exactly what drawing the season and the grey afresh would.
func a_change_of_grey_only_regreys() -> String:
	if not TileArt.has_sheets():
		return ""
	var ts: TileSet = TileArt.tileset(defs)
	var fresh: TileSet = TileArt.tileset(defs)
	TileArt.dress(ts, defs, [], "winter", "")
	for band in [2, 4, 1, 0, 3]:
		var t := Time.get_ticks_usec()
		TileArt.dress(ts, defs, [], "winter~%d" % band, "")
		var ms := (Time.get_ticks_usec() - t) / 1000.0
		fresh.remove_meta("seasoned_key")
		TileArt.dress(fresh, defs, [], "winter~%d" % band, "")
		if (ts.get_meta("img") as Image).get_data() != (fresh.get_meta("img") as Image).get_data():
			return "band %d kept differs from drawn afresh" % band
		if ms > 60.0:
			return "band %d took %.1f ms: the season was recoloured again" % [band, ms]
	if (ts.get_meta("seasoned") as Image).get_data() == (ts.get_meta("img") as Image).get_data():
		return "band 3 left the land its colour"
	TileArt.dress(ts, defs, [], "summer~2", "")
	TileArt.dress(fresh, defs, [], "summer~2", "")
	if (ts.get_meta("img") as Image).get_data() != (fresh.get_meta("img") as Image).get_data():
		return "a new season with a band differs"
	return ""


func the_grey_creeps_in_near_tainted_land() -> String:
	var w := _world(9)
	var pid := "brackenford"
	var pl = null
	for p in w.map.places:
		if String(p.id) == pid:
			pl = p
	if pl == null:
		return "no Brackenford"
	var reach := int(Strain.cfg(defs).get("reach", 0))
	var fade := float(_cfg().view_fade)
	var land: Rect2i = (pl.area as Rect2i).grow(reach)
	var cy := land.get_center().y
	var edge := land.end.x - 1
	if Hollow.view_band(w, defs, land.get_center()) != 0:
		return "grey before anything is tainted"
	Hollow.add(w, defs, pid, float(_cfg().full_at))
	var want := {"inside": [land.get_center(), 4], "at the edge": [Vector2i(edge, cy), 4],
		"half way out": [Vector2i(edge + int(fade / 2.0), cy), 2], "a quarter out": [Vector2i(edge + int(fade / 4.0), cy), 3],
		"beyond": [Vector2i(edge + int(fade) + 2, cy), 0]}
	for k in want:
		var at: Vector2i = want[k][0]
		if at.x >= int(w.map.width):
			return "the map is too narrow east of Brackenford for '%s'" % k
		var got := Hollow.view_band(w, defs, at)
		if got != int(want[k][1]):
			return "%s (%s): band %d, wanted %d" % [k, at, got, want[k][1]]
	# a lighter taint is a lighter grey, inside and fading the same way
	Hollow.add(w, defs, pid, -float(_cfg().full_at) * 0.4)
	if Hollow.view_band(w, defs, land.get_center()) != 3 or Hollow.view_band(w, defs, Vector2i(edge + int(fade / 2.0), cy)) != 1:
		return "at severity 0.6: inside %d, half way %d" % [Hollow.view_band(w, defs, land.get_center()), Hollow.view_band(w, defs, Vector2i(edge + int(fade / 2.0), cy))]
	# walking in from beyond, the grey only deepens; walking out, it only fades
	var last := -1
	for x in range(edge + int(fade) + 4, edge - 1, -1):
		var b := Hollow.view_band(w, defs, Vector2i(x, cy))
		if b < last:
			return "the grey lightened walking in, at x %d" % x
		last = b
	return ""


func nothing_on_screen_says_dark() -> String:
	var said := PackedStringArray()
	for k in Help.TITLES:
		said.append(Help.TITLES[k])
		said.append(Help.text(String(k), defs))
	for cid in Covenant.ORDER:
		said.append(Covenant.line(cid))
	for kind in ["spells", "goals", "items", "crops", "processes"]:
		for id in defs.ids(kind):
			said.append(String(defs.get_def(kind, id).get("label", "")))
	var g: Dictionary = defs.config.gods
	said.append(String(g.get("every_taboo_words", "")))
	for god in g.get("list", []):
		said.append(String(god.get("taboo_words", "")))
	said.append(JSON.stringify(defs.config.get("repute", {})))
	var w := _world()
	var pc = w.pc_entity()
	var other = _folk(w, String(Places.home_id(w, pc)))[0]
	for ev in [{"t": w.time, "kind": "cast", "who": [pc.id], "data": {"spell": "hearthglow", "kind": "utility", "need": "food", "drain": 20.0, "from": other.id, "target": -1}},
			{"t": w.time, "kind": "witnessed_dark", "who": [other.id, pc.id], "data": {"victim": pc.id, "need": "food"}},
			{"t": w.time, "kind": "spurned_dark", "who": [other.id, pc.id], "data": {}},
			{"t": w.time, "kind": "died", "who": [other.id], "data": {"cause": "the dark"}},
			{"t": w.time, "kind": "taboo_broken", "who": [pc.id], "data": {"g": String(g.list[0].id), "why": "dark"}},
			{"t": w.time, "kind": "hollow_land", "who": [], "data": {"place": "homestead"}},
			{"t": w.time, "kind": "let_god_go", "who": [other.id], "data": {"g": String(g.list[0].id), "place": "homestead"}},
			{"t": w.time, "kind": "tithed", "who": [pc.id, other.id], "data": {"spell": "hearthglow", "n": 2}}]:
		said.append(EventText.told(ev, w, defs))
	pc.spells = ["dark_art", "mend"]
	pc.skills["magic"] = 5.0
	for o in Tutor.options(w, defs, pc, other):
		said.append(" ".join(PackedStringArray(o.map(func(x): return str(x)))))
	said.append(Magic.experiment_refusal(w, defs, w.entities[other.id], "raise_thrall"))
	var bad := PackedStringArray()
	for s in said:
		var low := s.to_lower()
		for word in OLD:
			if low.contains(word):
				bad.append("\"%s\" in: %s" % [word, s.substr(maxi(0, low.find(word) - 40), 100)])
	if not bad.is_empty():
		return "%d left: %s" % [bad.size(), "; ".join(bad.slice(0, 4))]
	if not Help.text("dark", defs).contains("hollow art"):
		return "Help on the art doesn't name it"
	if not Help.text("dark", defs).contains("grey"):
		return "Help doesn't tell of the land going grey"
	return ""


func an_older_world_runs_as_before() -> String:
	# Two worlds of one seed, one with Hollow's config taken away (every hook then does nothing):
	# a few days on, the same draws, the same world.
	var cfg: Dictionary = defs.config.hollow
	var dicts := []
	var states := []
	for keep in [true, false]:
		if not keep:
			defs.config.erase("hollow")
		var w := _world(13)
		Sim.run(w, defs, 2 * Clock.DAY)
		defs.config["hollow"] = cfg
		states.append(w.rng.state)
		if Hollow.active(w):
			return "a world with nothing hollow switched it on"
		var d: Dictionary = Codec.to_dict(w, defs, "check")
		d.erase("saved_at_utc")
		dicts.append(JSON.stringify(d))
	if states[0] != states[1]:
		return "the draws differ: %d vs %d" % [states[0], states[1]]
	if dicts[0] != dicts[1]:
		return "the worlds differ after two days (%d vs %d chars)" % [String(dicts[0]).length(), String(dicts[1]).length()]
	# an old save (format 7) loads, nothing hollow in it, and steps
	var path := ProjectSettings.globalize_path("res://").path_join("../fixtures/saves/v7_lineage.json")
	if FileAccess.file_exists(path):
		var r := Store.read_world_file(path, defs)
		if r.world == null:
			return "v7: %s" % r.error
		var ow = r.world
		ow._defs = defs
		if Hollow.active(ow) or Hollow.any(ow):
			return "an old save came in hollow"
		Sim.run(ow, defs, Clock.HOUR)
	# taint and the descent go through a save and back
	var w2 := _world(13)
	var pc = w2.pc_entity()
	Hollow.add(w2, defs, "homestead", 42.5)
	pc.ai[Hollow.HOLLOW] = 1234
	var back: Dictionary = Codec.from_dict(Codec.to_dict(w2, defs, "check"), defs)
	var w3 = back.get("world")
	if w3 == null:
		return "reload: %s" % back.get("error", "?")
	if absf(Hollow.taint_of(w3, "homestead") - 42.5) > 0.001 or Hollow.hollow_of(w3.pc_entity()) != 1234 or not Hollow.active(w3):
		return "reload lost it: taint %.3f, mark %d" % [Hollow.taint_of(w3, "homestead"), Hollow.hollow_of(w3.pc_entity())]
	return ""
