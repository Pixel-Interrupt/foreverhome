extends SceneTree
## Fights remembered (0.43, sim/systems/fights.gd + view/fight_text.gd): a fight is written
## down once when its last fighter is out of it, kept past the event log's purge, told as
## sentences; a hunt of something that never struck back isn't a fight.
##   godot --headless --path game --script res://tools/check_fights.gd

const Defs := preload("res://sim/defs/defs.gd")
const Combat := preload("res://sim/systems/combat.gd")
const Animals := preload("res://sim/systems/animals.gd")
const Invariants := preload("res://sim/systems/invariants.gd")
const FightText := preload("res://view/fight_text.gd")
const Duel := preload("res://tools/duel_lib.gd")

var defs: Defs


func _initialize() -> void:
	defs = Defs.new()
	if not defs.load_dir("res://data"):
		print("data errors:\n" + "\n".join(defs.errors))
		quit(1)
		return
	var failed := 0
	for name in ["a_band_fight_is_written_down_once", "a_wolf_fight_is_written_down", "a_deer_hunt_is_not_a_fight",
			"the_record_outlives_the_purge", "it_is_told_in_sentences"]:
		var msg: String = call(name)
		print(("PASS " if msg == "" else "FAIL ") + name + ("" if msg == "" else ": " + msg))
		if msg != "":
			failed += 1
	print("ALL PASS" if failed == 0 else "FAILED %d" % failed)
	quit(0 if failed == 0 else 1)


func _fights(w) -> Array:
	return w.events.filter(func(e): return e.kind == "fight")


func _band(p_seed := 3):
	var w = Duel.world(defs, p_seed)
	var at := Duel.wild_tile(w, w.pc_entity().pos, 14, 5)
	var hs := []
	for i in 3:
		hs.append(Duel.person(w, defs, "House%d" % i, at + Vector2i(0, i - 1), ["spear"], "defensive", "melee"))
	var bs := []
	for i in 2:
		var b = Duel.person(w, defs, "Band%d" % i, at + Vector2i(4, i), ["club"], "aggressive", "melee")
		b.hostile = true
		bs.append(b)
	for i in bs.size():
		Combat.engage(w, defs, bs[i], hs[i])
	Duel.until_over(w, defs, 120)
	return [w, hs, bs]


func a_band_fight_is_written_down_once() -> String:
	var r = _band()
	var w = r[0]
	var f := _fights(w)
	if f.size() != 1:
		return "%d fight records (want 1)" % f.size()
	var ev = f[0]
	for x in r[1] + r[2]:
		if not int(x.id) in ev.who:
			return "%s missing from the record's who" % x.name
	var sides: Array = ev.data.sides
	var house_side := 0 if int(r[1][0].id) in sides[0] else 1
	for h in r[1]:
		if not int(h.id) in sides[house_side]:
			return "the household split across sides: %s" % [sides]
	for b in r[2]:
		if int(b.id) in sides[house_side]:
			return "a raider on the household's side: %s" % [sides]
	if (ev.data.lines as Array).is_empty():
		return "no lines"
	var p := Invariants.check(w, defs)
	return "" if p.is_empty() else "%s" % [p]


func a_wolf_fight_is_written_down() -> String:
	var w = Duel.world(defs, 5)
	var at := Duel.wild_tile(w, w.pc_entity().pos)
	var v = Duel.person(w, defs, "Villager", at, ["spear"], "aggressive", "melee")
	var wolf = Animals.spawn_at(w, defs, "wolf", at + Vector2i(2, 0))
	wolf.needs["food"] = 20.0
	Combat.engage(w, defs, wolf, v)
	Duel.until_over(w, defs, 90)
	var f := _fights(w)
	if f.size() != 1:
		return "%d records" % f.size()
	if not (f[0].data.beasts as Dictionary).has(str(wolf.id)):
		return "the wolf isn't named as a beast: %s" % [f[0].data]
	var side := FightText.sides_line(w, defs, f[0])
	return "" if "a wolf" in side and "Villager" in side else "sides line: " + side


func a_deer_hunt_is_not_a_fight() -> String:
	var w = Duel.world(defs, 7)
	var at := Duel.wild_tile(w, w.pc_entity().pos)
	var v = Duel.person(w, defs, "Hunter", at, ["spear"], "aggressive", "melee")
	if not defs.has("animals", "deer"):
		return ""
	var deer = Animals.spawn_at(w, defs, "deer", at + Vector2i(1, 0))
	Combat.engage(w, defs, v, deer)
	Duel.until_over(w, defs, 60)
	for ev in w.events:
		if ev.kind == "attacked" and int(ev.who[0]) == deer.id:
			return ""   # it fought back: then a record is right, nothing to check here
	return "" if _fights(w).is_empty() else "a deer hunt was written down as a fight"


func the_record_outlives_the_purge() -> String:
	var r = _band(4)
	var w = r[0]
	w.time += 90 * 86400
	w.purge_events()
	var kept := _fights(w).size()
	var blows: int = w.events.filter(func(e): return e.kind == "attacked").size()
	return "" if kept == 1 and blows == 0 else "after the purge: %d records, %d blows" % [kept, blows]


func it_is_told_in_sentences() -> String:
	var r = _band(6)
	var w = r[0]
	var f := _fights(w)
	if f.is_empty():
		return "no record"
	var lines: PackedStringArray = FightText.story(w, defs, f[0])
	var text := " ".join(lines)
	if lines.is_empty() or not text.ends_with("."):
		return "story: %s" % text
	for ln in lines:
		if ln[0] != ln[0].to_upper():
			return "a line not capitalised: " + ln
	var named := false
	for x in r[1] + r[2]:
		if String(x.name) in text:
			named = true
	return "" if named else "no fighter named: " + text
