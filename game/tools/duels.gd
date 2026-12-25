extends SceneTree
## The balance report for arms (0.42, piece A): scripted fights (tools/duel_lib.gd) over many
## seeds, printed as a table. Not a check (tools/check_arms.gd holds the lines); run it to see
## how the weapons fare, before and after a change:
##   godot --headless --path game --script res://tools/duels.gd -- --seeds 60
## Kits naming an item the data lacks are skipped (so it runs on an older tree too).

const Defs := preload("res://sim/defs/defs.gd")
const Duel := preload("res://tools/duel_lib.gd")
const Args := preload("res://tools/args.gd")

var defs: Defs


func _initialize() -> void:
	var args := Args.parse()
	var seeds := int(args.get("seeds", "40"))
	defs = Defs.new()
	if not defs.load_dir("res://data"):
		print("data errors:\n" + "\n".join(defs.errors))
		quit(1)
		return
	print("WOLF vs a villager (STR/DEX/WIL 10), the wolf charging from 3 tiles, %d seeds" % seeds)
	print("  %-34s %6s %6s %6s %6s %6s %6s" % ["kit / stance", "died", "hurt", "w.dead", "w.fled", "injur", "first"])
	for row in [
			[[], "defensive", "melee"], [["club"], "defensive", "melee"], [["knife"], "defensive", "melee"],
			[["spear"], "defensive", "melee"], [["spear"], "aggressive", "melee"], [["spear", "shield"], "protect", "melee"],
			[["spear", "hide_cloak"], "defensive", "melee"], [["iron_spear"], "defensive", "melee"],
			[["iron_spear", "shield", "hide_cloak", "iron_cap"], "defensive", "melee"], [["axe"], "aggressive", "melee"],
			[["axe", "shield"], "aggressive", "melee"], [["axe", "shield"], "protect", "melee"],
			[["sling"], "defensive", "ranged"], [["sling", "shield"], "defensive", "ranged"], [["bow"], "defensive", "ranged"],
			[["sling", "club"], "defensive", "ranged"], [["bow", "knife"], "defensive", "ranged"],
			[["club"], "subdue", "melee"]]:
		if not _have(row[0]):
			continue
		var t := {"died": 0, "hurt": 0, "wolf_dead": 0, "wolf_fled": 0, "injured": 0, "first": 0}
		for s in seeds:
			var r := Duel.wolf_duel(defs, 1000 + s, row[0], row[1], row[2])
			_problems(r)
			t.died += 0 if r.alive else 1
			t.hurt += 1 if r.alive and int(r.strength) < 10 else 0
			t.wolf_dead += 1 if r.wolf_dead else 0
			t.wolf_fled += 1 if r.wolf_fled and not r.wolf_dead else 0
			t.injured += 1 if r.injured else 0
			t.first += 1 if r.first == "villager" else 0
		print("  %-34s %6d %6d %6d %6d %6d %6d" % ["+".join(row[0]) + " " + row[1] + "/" + row[2], t.died, t.hurt, t.wolf_dead, t.wolf_fled, t.injured, t.first])
	print("\nTWO VILLAGERS: A (Aggressive) goes for B from 3 tiles, %d seeds" % seeds)
	print("  %-44s %6s %6s %6s %6s" % ["A kit vs B kit / B stance", "A dead", "B dead", "A fled", "B fled"])
	for row in [
			[["spear"], ["spear"], "defensive", "melee"], [["club"], ["spear"], "defensive", "melee"],
			[["axe"], ["spear", "shield"], "protect", "melee"], [["axe"], ["iron_spear", "shield"], "defensive", "melee"],
			[["iron_spear"], ["axe"], "aggressive", "melee"], [["spear"], ["bow"], "defensive", "ranged"],
			[["spear"], ["sling"], "defensive", "ranged"], [["spear", "hide_cloak"], ["spear", "hide_cloak"], "defensive", "melee"],
			[["spear"], ["sling", "club"], "defensive", "ranged"], [["spear"], ["bow", "knife"], "defensive", "ranged"],
			[["club"], ["sling", "knife"], "defensive", "ranged"]]:
		if not _have(row[0]) or not _have(row[1]):
			continue
		var t := {"a": 0, "b": 0, "af": 0, "bf": 0}
		for s in seeds:
			var r := Duel.pair_duel(defs, 2000 + s, row[0], ["aggressive", "melee"], row[1], [row[2], row[3]])
			_problems(r)
			t.a += 0 if r.a_alive else 1
			t.b += 0 if r.b_alive else 1
			t.af += 1 if r.a_fled else 0
			t.bf += 1 if r.b_fled else 0
		print("  %-44s %6d %6d %6d %6d" % ["+".join(row[0]) + " vs " + "+".join(row[1]) + " " + row[2], t.a, t.b, t.af, t.bf])
	print("\nA BAND of three (spear, spear, club; Aggressive) against a HOUSEHOLD of four, %d seeds" % seeds)
	print("  %-58s %6s %6s %6s %6s %6s %6s" % ["household", "h.dead", "h.STR-", "b.dead", "b.fled", "cleave", "stuns"])
	var band := [["spear"], ["spear"], ["club"]]
	for house in [
			[[["spear"], "defensive", "melee"], [["spear"], "defensive", "melee"], [["sling"], "defensive", "ranged"], [["club"], "defensive", "melee"]],
			[[["spear", "shield"], "protect", "melee"], [["axe"], "aggressive", "melee"], [["bow"], "defensive", "ranged"], [["club", "shield"], "defensive", "melee"]],
			[[["iron_spear", "shield", "iron_cap"], "protect", "melee"], [["axe", "iron_cap"], "aggressive", "melee"], [["bow"], "defensive", "ranged"], [["spear", "shield"], "defensive", "melee"]],
			[[[], "defensive", "melee"], [[], "defensive", "melee"], [[], "flee", "melee"], [["club"], "defensive", "melee"]]]:
		var ok := true
		for h in house:
			ok = ok and _have(h[0])
		if not ok:
			continue
		var t := {"hd": 0, "hh": 0, "bd": 0, "bf": 0, "cl": 0, "st": 0}
		for s in seeds:
			var r := Duel.band_fight(defs, 3000 + s, band, house)
			_problems(r)
			t.hd += int(r.house_dead)
			t.hh += int(r.house_hurt)
			t.bd += int(r.band_dead)
			t.bf += int(r.band_fled)
			t.cl += int(r.cleaves)
			t.st += int(r.stuns)
		var words := ", ".join(house.map(func(h): return ("+".join(h[0]) if not h[0].is_empty() else "fists") + " " + String(h[1]).left(4)))
		print("  %-58s %6d %6d %6d %6d %6d %6d" % [words, t.hd, t.hh, t.bd, t.bf, t.cl, t.st])
	quit(0)


func _have(kit: Array) -> bool:
	for item in kit:
		if not defs.has("items", String(item)):
			return false
	return true


func _problems(r: Dictionary) -> void:
	if not r.problems.is_empty():
		print("  INVARIANTS: %s" % r.problems)
