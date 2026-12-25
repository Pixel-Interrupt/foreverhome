extends SceneTree
## 0.95 (the designer: "after the 0.95 changes let's do some basic combat sims to see if we need to
## adjust anything else. I'm wondering if we need harder-hitting melee weapons to compensate for how
## good armour is but let's see"). Many seeded fights a matchup, both sides fought by the AI in the
## open, minute by minute until nobody is fighting. Only World, Combat, and the duel library.
##   godot --headless --path game --script res://tools/sim_combat095.gd [-- --n 40] [--only weapons,skill]
##       [--option base|dice|pierce|bonus] [--md /abs/out.md]
## Sections: `weapons` (each melee weapon against each armour level), `skill` (gaps 0, 5, 10, 20;
## with and without parry), `numbers` (1v2, 2v3), `shots` (archers against a shield wall; with and
## without blocks), `shield` (a shield and a weapon against a two-hander; with and without parry).
## A row: fights, side A's wins / draws / losses (%), mean rounds (first blow to the last fighter
## out), side A's damage a round, side B's, parries and blocks a fight.
## `--option`: the designer's what-ifs, applied to the data in memory only: `dice` (two-handers a die
## up), `pierce` (two-handers ignore 2 points of armour), `bonus` (two-handers +1 a blow).

const Defs := preload("res://sim/defs/defs.gd")
const World := preload("res://sim/state/world.gd")
const Sim := preload("res://sim/sim.gd")
const Combat := preload("res://sim/systems/combat.gd")
const Inventory := preload("res://sim/systems/inventory.gd")
const Duel := preload("res://tools/duel_lib.gd")
const Args := preload("res://tools/args.gd")

const LIMIT_MINUTES := 40
const PLAIN := ["steady", "curious"]
const MELEE := ["knife", "club", "spear", "iron_spear", "staff", "stone_axe", "axe", "pike", "greatsword", "maul"]
const ARMOUR := {"none": [], "hide (1)": ["hide_cloak"], "jerkin (3)": ["studded_jerkin"], "full (5)": ["studded_jerkin", "iron_cap", "hide_cloak"]}
const TWO_HANDED_DICE := {"stone_axe": "d10", "axe": "d12", "staff": "d8", "pike": "2d8", "greatsword": "2d8", "maul": "2d8"}

var defs: Defs
var n := 40
var option := "base"
var md := PackedStringArray()


func _initialize() -> void:
	defs = Defs.new()
	if not defs.load_dir("res://data"):
		print("data errors:\n" + "\n".join(defs.errors))
		quit(1)
		return
	for kind in defs.ids("animals"):
		defs.get_def("animals", kind).get("livestock", {}).erase("feral")
	var args := Args.parse()
	n = int(args.get("n", "40"))
	option = String(args.get("option", "base"))
	_apply(option)
	var only: Array = String(args.get("only", "")).split(",", false)
	_out("## option: %s (%d fights a row)\n" % [option, n])
	for sec in ["weapons", "skill", "numbers", "shots", "shield"]:
		if only.is_empty() or sec in only:
			call(sec)
	if args.has("md"):
		var f := FileAccess.open(String(args.md), FileAccess.WRITE)
		f.store_string("\n".join(md) + "\n")
	quit(0)


func _apply(option: String) -> void:
	for id in MELEE:
		var w: Dictionary = defs.get_def("items", id).get("weapon", {})
		if Arms_hands(w) != 2:
			continue
		match option:
			"dice":
				w["damage"] = String(TWO_HANDED_DICE.get(id, w.damage))
			"pierce":
				w["pierce"] = 2
			"bonus":
				w["bonus"] = 1


static func Arms_hands(w: Dictionary) -> int:
	return int(w.get("hands", 1))


func _out(line: String) -> void:
	print(line)
	md.append(line)


func _header(title: String) -> void:
	_out("\n### %s\n" % title)
	_out("| Matchup | n | A won % | draw % | A lost % | rounds | A dmg/round | B dmg/round | parries | blocks |")
	_out("|---|---|---|---|---|---|---|---|---|---|")


func _person(w: World, name: String, pos: Vector2i, kit: Array, intent: String, method: String, skill: float, hostile := false):
	var e = Duel.person(w, defs, name, pos, kit, intent, method)
	e.ai["traits"] = PLAIN.duplicate()
	e.skills["melee"] = skill
	e.skills["ranged"] = skill
	e.hostile = hostile
	return e


## One fight: `a` and `b` are lists of [kit, intent, method, skill]; B starts `gap` tiles off.
func _fight(p_seed: int, a: Array, b: Array, gap := 3) -> Dictionary:
	var w := Duel.world(defs, p_seed)
	var at := Duel.wild_tile(w, w.pc_entity().pos, 14, 6)
	var sa := []
	var sb := []
	for i in a.size():
		sa.append(_person(w, "A%d" % i, at + Vector2i(0, i - a.size() / 2), a[i][0], a[i][1], a[i][2], float(a[i][3])))
	for i in b.size():
		sb.append(_person(w, "B%d" % i, at + Vector2i(gap, i - b.size() / 2), b[i][0], b[i][1], b[i][2], float(b[i][3]), true))
	for i in maxi(sa.size(), sb.size()):
		Combat.engage(w, defs, sb[i % sb.size()], sa[i % sa.size()])
	var n0 := w.events.size()
	Duel.until_over(w, defs, LIMIT_MINUTES)
	var ids_a := {}
	for x in sa:
		ids_a[x.id] = true
	var out := {"rounds": 0.0, "dmg_a": 0, "dmg_b": 0, "parries": 0, "blocks": 0, "win": 0}
	var first := -1
	var last := -1
	var gone := {}   # out of the fight now: dead, beaten, or broken (until they rally)
	var all_ids := ids_a.duplicate()
	for x in sb:
		all_ids[x.id] = true
	for k in range(n0, w.events.size()):
		var ev = w.events[k]
		if ev.who.is_empty() or not all_ids.has(int(ev.who[0])):
			continue
		var who := int(ev.who[0])
		match String(ev.kind):
			"attacked":
				if first < 0:
					first = int(ev.t)
				last = int(ev.t)
				var d := int(ev.data.get("damage", 0))
				if ids_a.has(who):
					out.dmg_a += d
				else:
					out.dmg_b += d
				if ev.data.get("parried", false):
					out.parries += 1
				if ev.data.get("blocked", false):
					out.blocks += 1
			"fled", "morale_broke", "subdued", "died", "beaten":
				gone[who] = true
			"rallied":
				gone.erase(who)
		if out.win == 0:   # the first side wholly out of the fight loses it
			var a_out := sa.all(func(x): return gone.has(x.id) or not x.alive)
			var b_out := sb.all(func(x): return gone.has(x.id) or not x.alive)
			if a_out != b_out:
				out.win = -1 if a_out else 1
	if out.win == 0:   # nobody broke: whoever is left standing
		var a_up := sa.filter(func(x): return x.alive).size()
		var b_up := sb.filter(func(x): return x.alive).size()
		out.win = signi(a_up - b_up)
	if first >= 0:
		out.rounds = float(last - first) / float(defs.config.combat.round_seconds) + 1.0
	return out


func _row(label: String, a: Array, b: Array, gap := 3, seed0 := 9000) -> Dictionary:
	var acc := {"won": 0, "draw": 0, "lost": 0, "rounds": 0.0, "dmg_a": 0, "dmg_b": 0, "parries": 0, "blocks": 0}
	for i in n:
		var r := _fight(seed0 + i, a, b, gap)
		acc[["lost", "draw", "won"][int(r.win) + 1]] += 1
		acc.rounds += float(r.rounds)
		for k in ["dmg_a", "dmg_b", "parries", "blocks"]:
			acc[k] += int(r[k])
	var rounds := maxf(1.0, acc.rounds)
	_out("| %s | %d | %d | %d | %d | %.1f | %.2f | %.2f | %.1f | %.1f |" % [label, n, roundi(100.0 * acc.won / n), roundi(100.0 * acc.draw / n), roundi(100.0 * acc.lost / n),
			acc.rounds / n, acc.dmg_a / rounds, acc.dmg_b / rounds, float(acc.parries) / n, float(acc.blocks) / n])
	return acc


## Each melee weapon (Aggressive, unarmoured, melee 5) against a knife-fighter (Defensive, melee 5)
## in each armour.
func weapons() -> void:
	_header("Each melee weapon (A, Aggressive, no armour) against a knife (B, Defensive) in each armour; melee 5 both")
	for wpn in MELEE:
		if option != "base" and Arms_hands(defs.get_def("items", wpn).weapon) != 2:
			continue   # (the options change only the two-handers)
		for arm in ARMOUR:
			var bk: Array = ["knife"] + ARMOUR[arm]
			_row("%s v knife, %s" % [wpn, arm], [[[wpn], "aggressive", "melee", 5.0]], [[bk, "defensive", "melee", 5.0]])


## Knife against knife (both Defensive, a hide cloak each), A's melee skill above B's.
func skill() -> void:
	_header("Skill gaps: knife and hide cloak each; A Defensive at melee = the gap, B Aggressive at 0")
	for parry in [true, false]:
		Combat.parry_off = not parry
		for gap in [0, 5, 10, 20]:
			_row("gap %d, %s" % [gap, "parry" if parry else "no parry"], [[["knife", "hide_cloak"], "defensive", "melee", float(gap)]], [[["knife", "hide_cloak"], "aggressive", "melee", 0.0]])
	Combat.parry_off = false


## Outnumbered: a spear and shield (Defensive, melee 8) against two clubs; two against three.
func numbers() -> void:
	_header("Outnumbering: A spear, shield, and hide cloak (melee 8) against clubs (melee 3)")
	for parry in [true, false]:
		Combat.parry_off = not parry
		var pa := "parry" if parry else "no parry"
		_row("1 v 2, %s" % pa, [[["spear", "shield", "hide_cloak"], "defensive", "melee", 8.0]],
				[[["club"], "aggressive", "melee", 3.0], [["club"], "aggressive", "melee", 3.0]])
		_row("2 v 3, %s" % pa, [[["spear", "shield", "hide_cloak"], "defensive", "melee", 8.0], [["spear", "shield", "hide_cloak"], "defensive", "melee", 8.0]],
				[[["club"], "aggressive", "melee", 3.0], [["club"], "aggressive", "melee", 3.0], [["club"], "aggressive", "melee", 3.0]])
	Combat.parry_off = false


## Three archers (bows, ranged 5) against three spearmen coming from eight tiles, with no shield, a
## round shield, or a tower shield; and slingers against round shields.
func shots() -> void:
	_header("Shots against a shield wall: A three spearmen (Aggressive, melee 5) from 8 tiles; B three bows or slings (Defensive, ranged 5)")
	for blocks in [true, false]:
		Combat.block_off = not blocks
		var bl := "blocks" if blocks else "no blocks"
		for sh in ["", "shield", "tower_shield"]:
			if sh == "" and not blocks:
				continue
			var kit: Array = ["spear"] + ([sh] if sh != "" else [])
			var a := [[kit, "aggressive", "melee", 5.0], [kit, "aggressive", "melee", 5.0], [kit, "aggressive", "melee", 5.0]]
			_row("spears%s v bows, %s" % [(" + " + sh) if sh != "" else "", bl], a,
					[[["bow"], "defensive", "ranged", 5.0], [["bow"], "defensive", "ranged", 5.0], [["bow"], "defensive", "ranged", 5.0]], 8)
		var sa := [[["spear", "shield"], "aggressive", "melee", 5.0], [["spear", "shield"], "aggressive", "melee", 5.0], [["spear", "shield"], "aggressive", "melee", 5.0]]
		_row("spears + shield v slings, %s" % bl, sa,
				[[["sling", "knife"], "defensive", "ranged", 5.0], [["sling", "knife"], "defensive", "ranged", 5.0], [["sling", "knife"], "defensive", "ranged", 5.0]], 8)
	Combat.block_off = false


## A shield and a one-handed weapon against a two-hander, both in a studded jerkin, melee 5.
func shield() -> void:
	_header("A shield and a weapon (A, Defensive) against a two-hander (B, Aggressive); studded jerkin each, melee 5")
	for parry in [true, false]:
		Combat.parry_off = not parry
		var pa := "parry" if parry else "no parry"
		for pair in [["spear", "axe"], ["spear", "greatsword"], ["iron_spear", "maul"], ["club", "axe"], ["knife", "pike"]]:
			_row("%s + shield v %s, %s" % [pair[0], pair[1], pa], [[[pair[0], "shield", "studded_jerkin"], "defensive", "melee", 5.0]],
					[[[pair[1], "studded_jerkin"], "aggressive", "melee", 5.0]])
	Combat.parry_off = false
