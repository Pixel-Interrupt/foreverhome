extends SceneTree
## 0.47 speed (playtest: "walking around the map with this many villagers isn't as crisp as it was
## with 4 villagers"): every change for speed must leave the world exactly as it was. The player
## walks the benchmark's routes (tools/snap047_walk.gd: d-pad steps a tick at a time) on the player's
## day-6132 world and on a fresh one, and the sha256 of the saved world after the walk is
## compared with digests recorded on 0.46.0 (845189c) before any of the work. Also: a world
## saved and reloaded halfway, and two worlds walked turn about in one process (the caches are
## kept per world), end as they did then. tests/test_snap047.py runs it.
##   godot --headless --path game --script res://tools/check_snap047.gd [-- --only <name> ...] [--record]
## Without the player's export (EXPORT in snap047_walk.gd) their world's cases are skipped, saying so.
## --record prints the digests (run on 845189c with these tools to make the table below).

const Defs := preload("res://sim/defs/defs.gd")
const Walk := preload("res://tools/snap047_walk.gd")
const Codec := preload("res://sim/save/codec.gd")
const World := preload("res://sim/state/world.gd")

## Recorded on 845189c (0.46.0, before the speed work), with these tools.
## Re-recorded: 0.49: tier 3, doors, phone speed ("playtest_loop", "playtest_brackenford", "playtest_reloaded", "playtest_night", "fresh_loop")
## Re-recorded: 0.50: magic's price, who needs you, the margin, contagion, trouble that scales, firewood ("playtest_loop", "playtest_brackenford", "playtest_reloaded", "playtest_night", "fresh_loop")
## Re-recorded: 0.50.1: settlers in empty villages; sowings say whose home ("playtest_loop", "playtest_brackenford", "playtest_reloaded", "playtest_night", "fresh_loop")
## Re-recorded: 0.51: the homestead a village, a new world; 0.50.3 playtest notes ("playtest_loop", "playtest_brackenford", "playtest_reloaded", "playtest_night", "fresh_loop")
## Re-recorded: 0.52.0: training buildings and the longbow; exodus (data hash and villages of 8+); 0.51.2 teachers stay a round ("playtest_loop", "playtest_brackenford", "playtest_reloaded", "playtest_night", "fresh_loop")
## Re-recorded: 0.53.0: paths and desire lines; training/exodus tuning (founders build, lone founders, ceiling slows births); news 'said' ("playtest_loop", "playtest_brackenford", "playtest_reloaded", "playtest_night", "fresh_loop")
## Re-recorded: 0.53.0: villagers pave to stone buildings, outlying buildings joined, a stone a tile, grub stumps, exodus camp/year/children ("playtest_loop", "playtest_brackenford", "playtest_reloaded", "playtest_night", "fresh_loop")
## Re-recorded: 0.53.0: band-quarried rock is rubble; grub_stumps kind clear; trade by freshness ("playtest_loop", "playtest_brackenford", "playtest_reloaded", "playtest_night", "fresh_loop")
## Re-recorded: 0.54.0: themed villages, textiles (sheep at Eastmere, ferals), saplings; integration fixes ("playtest_loop", "playtest_brackenford", "playtest_reloaded", "playtest_night", "fresh_loop")
## Re-recorded: 0.54.1: plantings tended, need-driven planting, paths chore up, forge/quarry/stall art ("playtest_loop", "playtest_brackenford", "playtest_reloaded", "playtest_night", "fresh_loop")
## Re-recorded: 0.54.2: tools, traits, aim, feed, plans, pairs, roads/ore, harvest to a store with room ("playtest_loop", "playtest_brackenford", "playtest_reloaded", "playtest_night", "fresh_loop")
## Re-recorded: 0.55.0: the night spread over the small hours, the land's day by place, textiles put away, thralls follow ("playtest_loop", "playtest_brackenford", "playtest_reloaded", "playtest_night", "fresh_loop")
## Re-recorded: 0.56.0: the bigger map (format 15), one blow a strike, partners from far away ("playtest_loop", "playtest_brackenford", "playtest_reloaded", "playtest_night", "fresh_loop")
## Re-recorded: 0.57.0: the player's dev notes, the smoother home, spells re-priced ("playtest_loop", "playtest_brackenford", "playtest_reloaded", "playtest_night", "fresh_loop")
## Re-recorded: 0.57.0: crops keep what was grazed through a reload; the cat wants no autumn fodder; rabbits recover faster ("playtest_loop", "playtest_brackenford", "playtest_reloaded", "playtest_night", "fresh_loop")
## Re-recorded: 0.58.0: caster weapons and two hands, everything in its place, tend the land, smoother nights ("playtest_loop", "playtest_brackenford", "playtest_reloaded", "playtest_night", "fresh_loop")
## Re-recorded: 0.59.0: reputation, services, the playtest's fixes ("playtest_loop", "playtest_brackenford", "playtest_reloaded", "playtest_night", "fresh_loop")
## Re-recorded: 0.60.0: skill in the gathering, the faithful ("fresh_loop")
## Re-recorded: 0.60.0: glow, name scrub, playtest fixes, balance ("fresh_loop")
## Re-recorded: 0.60.0: lane fixes, sheep and smithing ("fresh_loop")
## Re-recorded: 0.61: households (put away near stores only, villagers stitch pelts, a pen's room is its own kind's) ("fresh_loop")
## Re-recorded: 0.61: put away near stores, pelts stitched, pens by kind, snow and rain by the air, got_away (merged) ("fresh_loop")
## Re-recorded: 0.62: items by what goes in (cloak and jerkin warmth, the maul, trade worths) ("fresh_loop")
## Re-recorded: 0.62: tents and rafts, one side in a raid, polish, items by what goes in (merged) ("fresh_loop")
## Re-recorded: 0.62.1: an icon for every item ("fresh_loop")
## Re-recorded: 0.63: armour to five, spells through it, ui063 ("fresh_loop")
## Re-recorded: 0.64: counterspells, auras, enchantments, rods, cats, refused bands ("fresh_loop")
## Re-recorded: 0.65: villagers and the handcart; the UI overhaul ("fresh_loop")
## Re-recorded: 0.66: the Arena, combat rules, lead them out ("fresh_loop")
## Re-recorded: 0.67: bands, formations, raids by day, flags ("fresh_loop")
## Re-recorded: 0.67.1: the Arena playtest (boar HP 20) ("fresh_loop")
## Re-recorded: 0.68: knowledge, calligraphy, pouches, fescue, bands charge, nerve 2d10, firebolt 15 ("fresh_loop")
## Re-recorded: 0.68 full lane fixes: seed stored where it is taken, a side as many as its foe holds at its first loss, the boar's nerve 11, the curious lean to calligraphy, the linen pouch from thread ("fresh_loop")
## Re-recorded: 0.68.1: armour kept in the armoury, armour on when threatened, taking apart through a stack ("fresh_loop")
## Re-recorded: 0.69: pacts, tithes and the Realm, defending and levies, the playtest fixes (deathcaps, scrolls in ruins, offers, crafting XP, mixed grades) ("fresh_loop")
## Re-recorded: 0.69.1: no tithe demanded in a new world's first week ("fresh_loop")
## Re-recorded: 0.70: crops, cows and pigs, sleeping herds, couples ("fresh_loop")
## Re-recorded: 0.70 full lane fixes: feed pools, saved rates rounded, looters, fights run themselves ("fresh_loop")
## Re-recorded: 0.71: prices follow need ("fresh_loop")
## Re-recorded: 0.72: home ground grows, tidying, stone tower, elders fight, stale asks lapse ("fresh_loop")
## Re-recorded: 0.72 late: village borders, housemates help with beasts, hungry pets ("fresh_loop")
## Re-recorded: 0.72.1 milk laid by in time (butter, what they'll drink kept, pressing first), a lone meat cooked ("fresh_loop")
## Re-recorded: 0.72.1 torches kept lit after dark (a log a night), a full pack spills onto a pile ("fresh_loop")
## Re-recorded: 0.72.1 merged: ford bridges, bands camp clear of villages, the band ask ("fresh_loop")
## Re-recorded: 0.73: gear on show, bands fight as one, housemates always come ("fresh_loop")
## Re-recorded: 0.74: villagers make clothes; beds for couples ("fresh_loop")
## Re-recorded: 0.76: Alchemist (roads of aims, luck, caches) ("fresh_loop")
## Re-recorded: 0.77: Viking (boats, walls, burning, razing, bands) ("fresh_loop")
## Re-recorded: 0.78: Culture War (draw, borders, taking villages in) ("fresh_loop")
## Re-recorded: 0.79.1: Cleaning House II (companies gone, simpler livestock, fires 4x and seasonal dressing, Aggressive goes in, raiders at the bubble edge) ("fresh_loop")
## Re-recorded: 0.80: Here Be Dragons (the world of maps, format 17; band orders; whole hours saved exactly) ("fresh_loop")
## Re-recorded: 0.81: Gods & religion (faith taken up at founding, offerings, shrines, belonging by faith) ("fresh_loop")
## Re-recorded: 0.82: the history keeps only the main points, spells grow and cool, the longship faces its way, the UI overhaul ("fresh_loop")
## Re-recorded: 0.83.2: Defensive's words, camp beds, band packs, raid thanks ("fresh_loop")
## Re-recorded: 0.83.3: batches of four, quarries on stone, graves given up, crossings home ("fresh_loop")
## Re-recorded: 0.84: children, covenants, dream, folk, boats ("fresh_loop")
## Re-recorded: 0.85: the release's own world ("fresh_loop")
## Re-recorded: 0.86: Hollow taint, stone chain, teaching floor ("fresh_loop")
## Re-recorded: 0.87: light, revenge, salt, the chapel gone, the herd's grain, a shared roof, camps clear of borders ("fresh_loop")
## Re-recorded: 0.87: the final cut (light, revenge, salt, chapel gone, herd's grain, shared roof, camps clear of borders, joint founding) ("fresh_loop")
## Re-recorded: 0.88: good days (mood above content, pets, paths, preserved food, boats and guests, neighbours trade, the jerkin ladder) ("fresh_loop")
## Re-recorded: 0.89: draughts and doses (healing draughts drunk in fights, winter doses, dose in hand, kit, remedies never spoil) ("fresh_loop")
## Re-recorded: 0.90: fire in the hands (witchfyre, join or stay; the grown map redrawn) ("fresh_loop")
## Re-recorded: 0.91: plain sight (snares, band types and following, the smith's gear day) ("fresh_loop")
## Re-recorded: 0.91.1: four ways (everyone walks four ways, the banked forge, building on trees, carcasses rot, the explored view) ("fresh_loop")
## Re-recorded: 0.92: far and wide (villages send exploring bands, kit by trip, belts, Tend, wolf packs) ("fresh_loop")
## Re-recorded: 0.93: cute villages (sites and looks by kind, naming cultures, reeds drink, path plans) ("fresh_loop")
## Re-recorded: 0.94: the death flow and new lands, failed spells wear off, guard rings, tents, browsers, spring planting, the stone axe taken over fists ("fresh_loop")
## Re-recorded: 0.94 (final): old guard villages ringed, a carried tent kept in the pack, the handcart's makings kept, the Shield spares the yielded, temple cost, dawn and dusk browsers ("fresh_loop")
## Re-recorded: 0.96: the release ("fresh_loop")
## Re-recorded: 0.95: the woods creep, glowing cairns, Oaksinging, parries and shields, walls and gates, rest abed; trees sung to saplings, full salt batches, gear taken back, felling covenants kept outside, sowing before frost ("fresh_loop")
## Re-recorded: 0.97: a fresh world joins its start village ("fresh_loop")
## Re-recorded: 0.99.1: firewood, a torch, or a writing beside you does as one in the pack; fed from beside (the same digest before and after 0.99.1's speed work) ("fresh_loop")
## Re-recorded: 1.0: climate by row, help by need, company when lonely, village projects, surplus, stand-ins, lessons at twice the pace, a soaking that dries ("fresh_loop")
## Re-recorded: 1.0.1: no offers mid-lesson, more than one partner keeps their bed, housemates see to the player's snares; the same in two runs ("fresh_loop")
## Re-recorded: 1.1: camps and makeshift things grow no ground, shut hearths, no lessons in the player's sleep, partners gather under one roof, a chat is a Social lesson's practice, lessons paced to one or two levels, villagers befriend strays, and young trees on forest repaired; the same in two runs ("fresh_loop")
## Re-recorded: 1.1 Hunting & Foraging: reach by the living land, tracks, traps, nets, pelts, nuts, Thornwall, the dog aboard ("fresh_loop")
## Re-recorded: 1.1: final, after the regression fixes (ford piles, sapling stamp) ("fresh_loop")
## Re-recorded: 1.2 Steel and Spoil: tools wear, steel, the smelter, ground dug out, new seams, making to sell, caravans, work parties, help dreams, the sumpter pack, bands provisioned and asked; the same in two runs ("fresh_loop")
## Re-recorded: 1.3 Mercantile on Godot 4.8: market day, the carrying trade, trading partners, warehouses, goods left to sell, dyes, hangings, the cartographer, tower maps, the 1.1 notes; the same in two runs ("fresh_loop")
## Re-recorded: 1.3: warehouse, villages dig their fields while the player is away, first-day page ("fresh_loop")
## Re-recorded: 1.3: the pits (edge and floor costs), the handaxe, taming, fire stores, smelter charcoal ("fresh_loop")
## Re-recorded: 1.3: Market Day, and the century's strain ("fresh_loop")
## Re-recorded: 1.3.2: whoever is freezing looks for warmth, a thing dyed or lined is made over once, one offer at a time, the net and spear kept ("fresh_loop")
## Re-recorded: 1.5: the weapons' one-handed and two-handed, and the posts that end a wall: the data's fingerprint only, the world after the walk the same in every other field ("fresh_loop")
## Re-recorded: 1.5: carts, crossings, seed and blight, fruit trees, rubble, ruins, finery, outlaws, cascading trade, and the bugs the last tests found ("fresh_loop")
## Re-recorded: 1.5: carts know their roads in skipped years, and are made of poles and reeds ("fresh_loop")
## Re-recorded: 1.5.1: a pen gives 16, lanterns out by day, offerings that spare the smiths', and the shot-at charge ("fresh_loop")
## Re-recorded: 1.5.4: the oxcart's note says what it looks like now: the data's fingerprint only (1.5.3 with that one line gives this same digest; 1.5.4's code with the old line gives 1.5.1's) ("fresh_loop")
## Re-recorded: 1.6: villages that work for more than food, projects, guards, and pits counted as far as homes may grow ("fresh_loop")
## Re-recorded: 1.6: finished clothes are dyed, not cloth; an oxcart is reached from all along it ("fresh_loop")
## Re-recorded: 1.6: a starving cat or dog goes off, a stray again ("fresh_loop")
## Re-recorded: 1.6: paths wear in the night, a pack is no cart, and an out forge is lit in one trip ("fresh_loop")
## Re-recorded: 1.7: healers and the sick on the road, robbers and animals, days out with a band, maps on the tower, what a project needs, and the pack's food ("fresh_loop")
const DIGESTS := {   # (re-recorded for 0.47 after deliberate fixes: waking opens the bubble, a fight that only holds ends, a first spell can be worked out; and wear and ruin. Re-recorded for 0.48 wild048: feral herds on load and at founding, rabbits, boar and more deer, a cap a side, the herd fed from every store at home)
	"playtest_loop": "988566a6e2c79cfe11fcc0027d48fdd694e2cb947ef73e0db3a60d64e41c8521",
	"playtest_brackenford": "f33871bb59d8ac24b1cb4a52df2cd1a593b86c0a49d9ff2d60af9d749fa35336",
	"playtest_reloaded": "11744885f38aeafa635afda27c54999edee7c860a651c630afb985185b9eed00",
	"fresh_loop": "4bca86769d1c9a02d6c68a7a69e9b70b4aab2ede42b11eaea6b350af56b588bd",
	"playtest_night": "aa5444fb2c31828531d35a2858e9e9f29f9ecc7dd910f8a986fcc57415ebb59f",
}

const HOURS := {"playtest_loop": 3.0, "playtest_brackenford": 3.0, "fresh_loop": 24.0}

var defs: Defs
var got := {}


func _initialize() -> void:
	defs = Defs.new()
	if not defs.load_dir("res://data"):
		print("data errors:\n" + "\n".join(defs.errors))
		quit(1)
		return
	var args := OS.get_cmdline_user_args()
	var failed := 0
	for name in ["site_for_is_the_old_scan", "an_autosave_writes_what_a_save_writes", "playtest_loop", "playtest_brackenford", "playtest_reloaded", "playtest_night", "fresh_loop", "two_worlds_turn_about"]:
		if args.has("--only") and not name in args:
			continue
		if name.begins_with("playtest") and not Walk.has_export():
			print("SKIP %s: no export at %s" % [name, Walk.EXPORT])
			continue
		var t0 := Time.get_ticks_msec()
		var msg: String = call(name)
		print(("PASS " if msg == "" else "FAIL ") + name + " (%.1f s)" % ((Time.get_ticks_msec() - t0) / 1000.0) + ("" if msg == "" else ": " + msg))
		if msg != "":
			failed += 1
	if args.has("--record"):
		for k in got:
			print("\t\"%s\": \"%s\"," % [k, got[k]])
	print("ALL PASS" if failed == 0 else "FAILED %d" % failed)
	quit(0 if failed == 0 else 1)


## `which` world walked `route` for `hours`: its digest.
func _walked(which: String, route: String, hours: float) -> String:
	var w = Walk.world(defs, which)
	Walk.walk(w, defs, Walk.route(w, route), int(hours * 720))
	return Walk.digest(w, defs)


func _compare(name: String, digest: String) -> String:
	got[name] = digest
	var want: String = DIGESTS.get(name, "")
	if want == "" or OS.get_cmdline_user_args().has("--record"):
		return ""
	return "" if digest == want else "digest %s, on 0.46.0 %s" % [digest, want]


func playtest_loop() -> String:
	return _compare("playtest_loop", _walked("playtest", "loop", HOURS.playtest_loop))


func playtest_brackenford() -> String:
	return _compare("playtest_brackenford", _walked("playtest", "brackenford", HOURS.playtest_brackenford))


## The walk round the homestead, then the player stands in the yard through the evening and
## the night (the villagers' suppers, beds, fires, the day's turn at midnight) to 07:40.
func playtest_night() -> String:
	var w = Walk.world(defs, "playtest")
	Walk.walk(w, defs, Walk.route(w, "loop"), int(HOURS.playtest_loop * 720))
	Walk.walk(w, defs, [], 15 * 720)
	return _compare("playtest_night", Walk.digest(w, defs))


func fresh_loop() -> String:
	return _compare("fresh_loop", _walked("fresh", "loop", HOURS.fresh_loop))


## Walked half way, saved and loaded (a new World: every cache keyed by the old one is no use
## to it), walked on: the same world as on 0.46.0 doing the same.
func playtest_reloaded() -> String:
	var w = Walk.world(defs, "playtest")
	var route: Array = Walk.route(w, "loop")
	var half := int(HOURS.playtest_loop * 720) / 2
	var r: Dictionary = Walk.walk(w, defs, route, half)
	var json := JSON.new()
	json.parse(Codec.to_json(Codec.to_dict(w, defs, "x")))
	var w2 = Codec.from_dict(json.data, defs).world
	if w2 == null:
		return "could not reload"
	w2._defs = defs
	var rest: Array = route.slice(r.at) + route.slice(0, r.at)
	Walk.walk(w2, defs, rest, int(HOURS.playtest_loop * 720) - half)
	return _compare("playtest_reloaded", Walk.digest(w2, defs))


## The player's world and a fresh one walked turn about, a stretch each, in one process: each ends
## as it does walked alone (playtest_loop, fresh_loop).
func two_worlds_turn_about() -> String:
	var worlds := []
	for which in ["fresh", "playtest"] if Walk.has_export() else ["fresh"]:
		var w = Walk.world(defs, which)
		worlds.append({"w": w, "route": Walk.route(w, "loop"), "left": int(HOURS[which + "_loop"] * 720), "name": which + "_loop"})
	var rounds := 6
	for k in rounds:
		for s in worlds:
			var n: int = s.left / (rounds - k)
			var r: Dictionary = Walk.walk(s.w, defs, s.route, n)
			s.route = s.route.slice(r.at) + s.route.slice(0, r.at)
			s.left -= n
	for s in worlds:
		var d := Walk.digest(s.w, defs)
		var want: String = got.get(s.name, DIGESTS.get(s.name, ""))
		if want != "" and d != want:
			return "%s walked turn about: %s, alone %s" % [s.name, d, want]
	return ""


## Priorities.site_for (read once a call into corner sums) picks the site the old tile-by-tile
## scan picked: every buildable type, at every place's area and at rectangles about the map,
## on the player's world (crowded after a century) and a fresh one.
func site_for_is_the_old_scan() -> String:
	var Priorities = load("res://sim/systems/priorities.gd")
	var n := 0
	for which in ["playtest", "fresh"] if Walk.has_export() else ["fresh"]:
		var w = Walk.world(defs, which)
		var rects: Array = []
		for p in w.map.places:
			rects.append(p.area)
			rects.append(Rect2i(p.area).grow(6))
		for k in 16:
			rects.append(Rect2i(w.rng.randi_range(0, w.map.width - 30), w.rng.randi_range(0, w.map.height - 30), w.rng.randi_range(3, 30), w.rng.randi_range(3, 30)))
		var shapes := {}   # (a site hangs on the footprint, and on whether it is a field)
		for type in defs.ids("structures"):
			var d: Dictionary = defs.get_def("structures", type)
			var shape := "%s %s" % [d.get("footprint"), type == Priorities.FIELD]
			if not d.has("build") or d.has("bridge") or shapes.has(shape):
				continue
			shapes[shape] = true
			for r in rects:
				var fast: Vector2i = Priorities.site_for(w, defs, r, type)
				var slow: Vector2i = Priorities._site_for_slow(w, defs, r, type)
				n += 1
				if fast != slow:
					return "%s %s at %s: %s, the old scan %s" % [which, type, r, fast, slow]
	print("  %d sites compared" % n)
	return ""


## The autosave (Store.save_async: history, obituaries and opinions handed to the worker, not
## copied on the main thread) writes the very file a save does, on the player's world after a walk
## (a death or two in it, the history long) and a fresh one; and the world it leaves goes on as
## the saved one does.
func an_autosave_writes_what_a_save_writes() -> String:
	var Store = load("res://sim/save/store.gd")
	for which in ["playtest", "fresh"] if Walk.has_export() else ["fresh"]:
		var w = Walk.world(defs, which)
		Walk.walk(w, defs, Walk.route(w, "loop"), 720)
		var base := OS.get_user_data_dir().path_join("check_snap047")
		var a = Store.new(base.path_join("a"))
		var b = Store.new(base.path_join("b"))
		DirAccess.make_dir_recursive_absolute(base.path_join("a"))
		DirAccess.make_dir_recursive_absolute(base.path_join("b"))
		w.save_seq = 0
		a.save_async(w, defs, "x")
		a.flush()
		w.save_seq = 0
		b.save(w, defs, "x")
		var ta := _unstamped(base.path_join("a").path_join(Store.MAIN))
		var tb := _unstamped(base.path_join("b").path_join(Store.MAIN))
		if ta == "" or ta != tb:
			return "%s: the autosave's file (%d) is not the save's (%d)" % [which, ta.length(), tb.length()]
	return ""


func _unstamped(path: String) -> String:
	var d = JSON.parse_string(FileAccess.get_file_as_string(path))
	if not d is Dictionary:
		return ""
	d.erase("saved_at_utc")
	return JSON.stringify(d)
