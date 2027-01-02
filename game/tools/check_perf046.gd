extends SceneTree
## 0.46's speed work on the day step must not change what a skip makes. Ten years skipped on
## seeds 3 and 11 must give the very same world, to the byte, as before the work: the sha256
## of the saved form (less the save time) is compared with digests recorded on 0.45.0
## (ed782e2) before any of it. A digest a year is printed, to find where a change parts ways.
## tests/test_perf046.py runs it.
##   godot --headless --path game --script res://tools/check_perf046.gd [-- --years 10 --seeds 3,11]
## The digests stand for "what a skip did in 0.45": a deliberate change to the day step (a new
## rule, a balance change) changes them, and is re-recorded with `-- --record` (prints the
## new DIGESTS block to paste in). A speed change must never need that.

const Defs := preload("res://sim/defs/defs.gd")
const World := preload("res://sim/state/world.gd")
const Clock := preload("res://sim/core/clock.gd")
const Chronicle := preload("res://sim/systems/chronicle.gd")
const Skip := preload("res://sim/systems/skip.gd")
const Codec := preload("res://sim/save/codec.gd")
const Store := preload("res://sim/save/store.gd")
const Args := preload("res://tools/args.gd")

## Recorded on 0.45.0 (ed782e2), before the speed work: seed -> sha256 after YEARS years.
## Re-recorded for 0.46 learning (systems/leanings.gd): a deliberate change to what the day
## step does (lessons, aims and spare hours by leaning), so a new "what a skip does".
const YEARS := 10
## Re-recorded: 0.49: tier 3, doors, phone speed (3, 11, RELOADED)
## Re-recorded: 0.50: magic's price, who needs you, the margin, contagion, trouble that scales, firewood (3, 11, RELOADED)
## Re-recorded: 0.50.1: settlers in empty villages; sowings say whose home (3, 11, RELOADED)
## Re-recorded: 0.51: the homestead a village, a new world; 0.50.3 playtest notes (3, 11, RELOADED)
## Re-recorded: 0.52.0: training buildings and the longbow; exodus (data hash and villages of 8+); 0.51.2 teachers stay a round (3, 11, RELOADED)
## Re-recorded: 0.53.0: paths and desire lines; training/exodus tuning (founders build, lone founders, ceiling slows births); news 'said' (3, 11, RELOADED)
## Re-recorded: 0.53.0: villagers pave to stone buildings, outlying buildings joined, a stone a tile, grub stumps, exodus camp/year/children (3, 11, RELOADED)
## Re-recorded: 0.53.0: band-quarried rock is rubble; grub_stumps kind clear; trade by freshness (3, 11, RELOADED)
## Re-recorded: 0.54.0: themed villages, textiles (sheep at Eastmere, ferals), saplings; integration fixes (3, 11, RELOADED)
## Re-recorded: 0.54.1: plantings tended, need-driven planting, paths chore up, forge/quarry/stall art (3, 11, RELOADED)
## Re-recorded: 0.54.2: tools, traits, aim, feed, plans, pairs, roads/ore, harvest to a store with room (3, 11, RELOADED)
## Re-recorded: 0.55.0: the night spread over the small hours, the land's day by place, textiles put away, thralls follow (3, 11, RELOADED)
## Re-recorded: 0.56.0: the bigger map (format 15), one blow a strike, partners from far away (3, 11, RELOADED)
## Re-recorded: 0.57.0: the player's dev notes, the smoother home, spells re-priced (3, 11, RELOADED)
## Re-recorded: 0.57.0: crops keep what was grazed through a reload; the cat wants no autumn fodder; rabbits recover faster (3, 11, RELOADED)
## Re-recorded: 0.58.0: caster weapons and two hands, everything in its place, tend the land, smoother nights (3, 11, RELOADED)
## Re-recorded: 0.59.0: reputation, services, the playtest's fixes (3, 11, RELOADED)
## Re-recorded: 0.60.0: skill in the gathering, the faithful (3, 11, RELOADED)
## Re-recorded: 0.60.0: glow, name scrub, playtest fixes, balance (3, 11, RELOADED)
## Re-recorded: 0.60.0: lane fixes, sheep and smithing (3, 11, RELOADED)
## Re-recorded: 0.61: households (put away near stores only, villagers stitch pelts, a pen's room is its own kind's) (3, 11, RELOADED)
## Re-recorded: 0.61: put away near stores, pelts stitched, pens by kind, snow and rain by the air, got_away (merged) (3, 11, RELOADED)
## Re-recorded: 0.62: items by what goes in (cloak and jerkin warmth, the maul, trade worths) (3, 11, RELOADED)
## Re-recorded: 0.62: tents and rafts, one side in a raid, polish, items by what goes in (merged) (3, 11, RELOADED)
## Re-recorded: 0.63: game sought where the trees stand, cooking away from the player, bands moving on, sheltering and seeking refuge, the tending and water wants (3, 11, RELOADED)
## Re-recorded: 0.63: sim063 merged onto 0.62.1 (icons, joining fights) (3, 11, RELOADED)
## Re-recorded: 0.63: armour to five, spells through it, ui063 (3, 11, RELOADED)
## Re-recorded: 0.64: counterspells, auras, enchantments, rods, cats, refused bands (3, 11, RELOADED)
## Re-recorded: 0.65: villagers and the handcart; the UI overhaul (3, 11, RELOADED)
## Re-recorded: 0.66: the Arena, combat rules, lead them out (3, 11, RELOADED)
## Re-recorded: 0.67: bands, formations, raids by day, flags (3, 11, RELOADED)
## Re-recorded: 0.67.1: the Arena playtest (boar HP 20, slain words) (3, 11, RELOADED)
## Re-recorded: 0.68: knowledge, calligraphy, pouches, fescue, bands charge, nerve 2d10, firebolt 15 (3, 11, RELOADED)
## Re-recorded: 0.68 full lane fixes: seed stored where it is taken, a side as many as its foe holds at its first loss, the boar's nerve 11, the curious lean to calligraphy, the linen pouch from thread (3, 11, RELOADED)
## Re-recorded: 0.68.1: armour kept in the armoury, armour on when threatened, taking apart through a stack (3, 11, RELOADED)
## Re-recorded: 0.69: pacts, tithes and the Realm, defending and levies, the playtest fixes (deathcaps, scrolls in ruins, offers, crafting XP, mixed grades) (3, 11, RELOADED)
## Re-recorded: 0.70: new crops and the ground's heart, cows and pigs, herds that sleep and huddle, a couple in every village (3, 11, RELOADED)
## Re-recorded: 0.70 full lane fixes: feed pools by main feed, saved rates rounded, looters fought, fights run themselves (3, 11, RELOADED)
## Re-recorded: 0.71: prices follow need (3, 11, RELOADED)
## Re-recorded: 0.72: home ground grows, tidying, stone tower, elders fight, stale asks lapse (3, 11, RELOADED)
## Re-recorded: 0.72 late: housemates help with beasts, hungry pets (3, 11, RELOADED)
## Re-recorded: 0.72.1: milk laid by in time (butter, what they'll drink kept, pressing first), a lone meat cooked (3, 11, RELOADED)
## Re-recorded: 0.72.1: torches kept lit after dark (a log a night), a full pack spills onto a pile (3, 11, RELOADED)
## Re-recorded: 0.72.1 merged: ford bridges, bands camp clear of villages, the band ask (3, 11, RELOADED)
## Re-recorded: 0.73: gear on show, bands fight as one, housemates always come, the notification cursor (3, 11, RELOADED)
## Re-recorded: 0.74: villagers make clothes; beds for couples (3, 11, RELOADED)
## Re-recorded: 0.76: Alchemist (roads of aims, luck, caches) (3, 11, RELOADED)
## Re-recorded: 0.77: Viking (boats, walls, burning, razing, bands) (3, 11, RELOADED)
## Re-recorded: 0.78: Culture War (draw, borders, taking villages in) (3, 11, RELOADED)
## Re-recorded: 0.79.1: Cleaning House II (companies gone, simpler livestock, fires 4x and seasonal dressing, Aggressive goes in, raiders at the bubble edge) (3, 11, RELOADED)
## Re-recorded: 0.80: Here Be Dragons (the world of maps, format 17; band orders; whole hours saved exactly) (3, 11, RELOADED)
## Re-recorded: 0.81: Gods & religion (faith taken up at founding, offerings, shrines, belonging by faith) (3, 11, RELOADED)
## Re-recorded: 0.82: the history keeps only the main points, spells grow and cool, the longship faces its way, the UI overhaul (3, 11, RELOADED)
## Re-recorded: 0.83.2: Defensive's words, camp beds, band packs, raid thanks (3, 11, RELOADED)
## Re-recorded: 0.83.3: batches of four, quarries on stone, graves given up, crossings home (3, 11, RELOADED)
## Re-recorded: 0.84: children, covenants, dream, folk, boats (3, 11, RELOADED)
## Re-recorded: 0.85: the release's own world (3, 11, RELOADED)
## Re-recorded: 0.86: Hollow taint, stone chain, teaching floor (3, 11, RELOADED)
## Re-recorded: 0.87: light, revenge, salt, the chapel gone, the herd's grain, a shared roof, camps clear of borders (3, 11, RELOADED)
## Re-recorded: 0.87: the final cut (light, revenge, salt, chapel gone, herd's grain, shared roof, camps clear of borders, joint founding) (3, 11, RELOADED)
## Re-recorded: 0.88: good days (mood above content, pets, paths, preserved food, boats and guests, neighbours trade, the jerkin ladder) (3, 11, RELOADED)
## Re-recorded: 0.89: draughts and doses (healing draughts drunk in fights, winter doses, dose in hand, kit, remedies never spoil) (3, 11, RELOADED)
## Re-recorded: 0.90: fire in the hands (witchfyre, join or stay; the grown map redrawn) (3, 11, RELOADED)
## Re-recorded: 0.91: plain sight (snares, band types and following, the smith's gear day) (3, 11, RELOADED)
## Re-recorded: 0.91.1: four ways (everyone walks four ways, the banked forge, building on trees, carcasses rot, the explored view) (3, 11, RELOADED)
## Re-recorded: 0.92: far and wide (villages send exploring bands, kit by trip, belts, Tend, wolf packs, teachers and a village well off on made maps) (3, 11, RELOADED)
## Re-recorded: 0.93: cute villages (sites and looks by kind, naming cultures, reeds drink, path plans, the headship card, saved inputs less likely in a row) (3, 11, RELOADED)
## Re-recorded: 0.94: the death flow and new lands, failed spells wear off, guard rings, tents, browsers, spring planting, the stone axe taken over fists (3, 11, RELOADED)
## Re-recorded: 0.94 (final): old guard villages ringed, a carried tent kept in the pack, the handcart's makings kept, the Shield spares the yielded, temple cost, dawn and dusk browsers (3, 11, RELOADED)
## Re-recorded: 0.97: the start village joined, sited by its kind, and kept by its own name; crushing blows; full packs emptied where they stand; the stump song in the woods; paths sing saplings aside; false tales found out once (3, 11, RELOADED)
## Re-recorded: 0.96: seekers, snares, gods at creation, covenant expulsions, stance cards, prospectors, smelting, burial grounds, moving in, strays (3, 11, RELOADED)
## Re-recorded: 0.95: the woods creep, glowing cairns, Oaksinging, parries and shields, walls and gates, rest abed; trees sung to saplings, full salt batches, gear taken back, felling covenants kept outside, sowing before frost (3, 11, RELOADED)
## Re-recorded: 0.99.1: firewood, a torch, or a writing beside you does as one in the pack; fed from beside (3, 11, RELOADED)
## Re-recorded: 1.0: climate by row, help by need, company when lonely, village projects, surplus, stand-ins, lessons at twice the pace, a soaking that dries; the same in two runs (3, 11, RELOADED)
## Re-recorded: 1.0.1: no offers mid-lesson, more than one partner keeps their bed, housemates see to the player's snares; the same in two runs (3, 11, RELOADED)
## Re-recorded: 1.1: camps and makeshift things grow no ground, shut hearths, no lessons in the player's sleep, partners gather under one roof, a chat is a Social lesson's practice, lessons paced to one or two levels, villagers befriend strays, and young trees on forest repaired; the same in two runs (3, 11, RELOADED)
## Re-recorded: 1.1 Hunting & Foraging: reach by the living land, tracks, traps, nets, pelts, nuts, Thornwall, the dog aboard (3, 11, RELOADED)
## Re-recorded: 1.1: final, after the regression fixes (ford piles, sapling stamp) (3, 11, RELOADED)
## Re-recorded: 1.2 Steel and Spoil: tools wear, steel, the smelter, ground dug out, new seams, making to sell, caravans, work parties, help dreams, the sumpter pack, bands provisioned and asked; the same in two runs (3, 11, RELOADED)
## Re-recorded: 1.3 Mercantile on Godot 4.8: market day, the carrying trade, trading partners, warehouses, goods left to sell, dyes, hangings, the cartographer, tower maps, the 1.1 notes; the same in two runs (3, 11, RELOADED)
## Re-recorded: 1.3: warehouse, villages dig their fields while the player is away, first-day page (3, 11, RELOADED)
## Re-recorded: 1.3: the pits (edge and floor costs), the handaxe, taming, fire stores, smelter charcoal (3, 11, RELOADED)
## Re-recorded: 1.3: Market Day, and the century's strain (3, 11, RELOADED)
## Re-recorded: 1.3.2: markets draw neighbours by what they have to trade, a lack nobody can meet keeps nobody home, the rounds' rolls even and apart (3, 11, RELOADED)
## Re-recorded: 1.3.2: whoever is freezing looks for warmth, a thing dyed or lined is made over once, one offer at a time, the net and spear kept (3, 11, RELOADED)
## Re-recorded: 1.5: carts, crossings, seed and blight, fruit trees, rubble, ruins, finery, outlaws, cascading trade, and the bugs the last tests found (3, 11, RELOADED)
## Re-recorded: 1.5: carts know their roads in skipped years, and are made of poles and reeds (3, 11, RELOADED)
## Re-recorded: 1.5.1: a pen gives 16, lanterns out by day, offerings that spare the smiths', and the shot-at charge (3, 11, RELOADED)
## Re-recorded: 1.5.5: the oxcart's note reworded in the data; 1.5.5's code with the old note gives the digests it replaces (3, 11, RELOADED)
## Re-recorded: 1.6: villages that work for more than food, projects, guards, and pits counted as far as homes may grow (3, 11, RELOADED)
## Re-recorded: 1.6: finished clothes are dyed, not cloth; an oxcart is reached from all along it (3, 11, RELOADED)
## Re-recorded: 1.6: a starving cat or dog goes off, a stray again (3, 11, RELOADED)
## Re-recorded: 1.6: paths wear in the night, a pack is no cart, and an out forge is lit in one trip (3, 11, RELOADED)
## Re-recorded: 1.7: healers and the sick on the road, robbers and animals, days out with a band, maps on the tower, what a project needs, and the pack's food (3, 11, RELOADED)
## Re-recorded: 1.7.1: a varied plate, and a feast for whoever missed the last (3, 11)
## Re-recorded: 1.7.1: a varied plate, and a feast for whoever missed the last (RELOADED)
const DIGESTS := {
	3: "f9275b64c2d02a84041d672784cf9e63328d0fe4a49b86fd429868f4172e45c1",
	11: "acf43e493a9e7967a98fe6197cdba9e647a4158674cb1f0b79450b7330834ea3",
}   # (re-recorded for 0.46 as merged: upgrades, crafting, learning and the years' economy change what a skip does, on purpose; 0.47 decay: buildings wear, households mend, the empty fall to ruin; 0.48 wild048: feral herds placed at founding and living through the day step, the herd fed from every store at home)

## The same, for a skip of seed 7 saved and loaded after 3 years and run on to 6 (see below).
const RELOADED := ["9f0be85cfeefde2d35745c81ae47739649e79448e88d128b8bf830952c5d7763", "4d6d7ef30d8a00e234905dc23fefba40b89cb6da5e7e80e6227e5d2e2b8ba85d"]   # (0.47 decay, recorded on word after the speed work and fixes merged; re-recorded for 0.48 wild048: feral herds, feeding from every store; and again with graves048 merged)

var defs: Defs


func _initialize() -> void:
	defs = Defs.new()
	if not defs.load_dir("res://data"):
		print("data errors:\n" + "\n".join(defs.errors))
		quit(1)
		return
	var args := Args.parse()
	var years := int(args.get("years", str(YEARS)))
	var seeds := []
	for s in str(args.get("seeds", "3,11")).split(","):
		seeds.append(int(s))
	var failed := 0
	for s in seeds:
		var t0 := Time.get_ticks_msec()
		var got := _skip(s, years)
		var ms := Time.get_ticks_msec() - t0
		var want: String = DIGESTS.get(s, "") if years == YEARS else ""
		var ok := want == "" or got == want
		if args.has("record"):
			print("\t%d: \"%s\"," % [s, got])
			continue
		print("%s seed %d, %d years in %.1f s: %s" % ["PASS" if ok else "FAIL", s, years, ms / 1000.0, got])
		if not ok:
			print("  expected %s" % want)
			failed += 1
	if not args.has("seeds"):
		# The caches the speed work added are kept per world and per definitions: a world saved
		# and loaded halfway through a skip, run a year about with the one that was saved (each
		# one's caches in use while the other's are about), ends as it did on 0.45.0. (On 0.45.0
		# itself the two part ways in year 4: a skip resumed from a save is not quite the skip
		# that went on. That predates 0.46 and is recorded here as it was, not mended.)
		var got: Array = _reload_halfway(7, 6)
		if args.has("record"):
			print("\tRELOADED: %s" % [got])
		else:
			var ok: bool = got == RELOADED
			print(("PASS" if ok else "FAIL") + " a skip saved and loaded halfway ends as on 0.45.0: %s" % [got])
			if not ok:
				print("  expected %s" % [RELOADED])
				failed += 1
	print("ALL PASS" if failed == 0 else "FAILED %d" % failed)
	quit(0 if failed == 0 else 1)


## [the saved world's digest, the reloaded one's] after `years` years, saved at half way.
func _reload_halfway(p_seed: int, years: int) -> Array:
	var w := World.new()
	w.found(defs, p_seed, "2026-01-01T00:00:00Z")
	Skip.begin(w, defs)
	var per := Clock.year_days(defs.config.calendar)
	Chronicle.run_days(w, defs, per * (years / 2))
	var st := Store.new(ProjectSettings.globalize_path("user://check_perf046_tmp"))
	st.wipe()
	st.save(w, defs, "t")
	var w2: World = st.load_world(defs).world
	st.wipe()
	w2.skipping = true   # (not saved: a skip resumed from a save is one the screen takes up again)
	for y in range(years / 2, years):
		Chronicle.run_days(w, defs, per)
		Chronicle.run_days(w2, defs, per)
	return [_digest(w), _digest(w2)]


func _skip(p_seed: int, years: int) -> String:
	var w := World.new()
	w.found(defs, p_seed, "2026-01-01T00:00:00Z")
	Skip.begin(w, defs)
	var per := Clock.year_days(defs.config.calendar)
	for y in years:
		Chronicle.run_days(w, defs, per)
		print("  seed %d year %d: %s" % [p_seed, y + 1, _digest(w).substr(0, 16)])
	return _digest(w)


func _digest(w: World) -> String:
	var d := Codec.to_dict(w, defs, "t")
	d.erase("saved_at_utc")
	return Codec.to_json(d).sha256_text()
