extends SceneTree
## 1.6 (pick_your_traits): the traits a player picks as their character is made. Check names are the ledger's proof:
##  - picked_for_life: a new world's player made Solitary is, and still is after three seasons lived as nobody
##    solitary would, and saved and opened again; the one place left empty is earned by play, and can be lost;
##  - none_one_or_two: none picked starts with none, as before; two picked are both held and nothing earned adds a third;
##    a third, an unknown one, one named twice, and an opposite are left out;
##  - never_an_opposite: with a trait picked, no amount of its opposite's deeds makes the opposite theirs, nor is it shown
##    as forming;
##  - a_newcomer_too: a character who comes to a world already made has the ones picked for them; and stepping back to be
##    one of the village, keeps them;
##  - each_is_explained: every trait says what it does for the player.
##   godot --headless --path game --script res://tools/check_nature160.gd [-- --only NAME]

const Defs := preload("res://sim/defs/defs.gd")
const World := preload("res://sim/state/world.gd")
const Codec := preload("res://sim/save/codec.gd")
const Args := preload("res://tools/args.gd")
const Nature := preload("res://sim/systems/nature.gd")
const Traits := preload("res://sim/systems/traits.gd")
const Commands := preload("res://sim/core/commands.gd")
const Clock := preload("res://sim/core/clock.gd")

const NAMES := ["picked_for_life", "none_one_or_two", "never_an_opposite", "a_newcomer_too", "each_is_explained"]

var defs


func _initialize() -> void:
	defs = Defs.new()
	if not defs.load_dir("res://data"):
		print("data errors:\n" + "\n".join(defs.errors))
		quit(1)
		return
	var only := String(Args.parse().get("only", ""))
	var failed := 0
	for name in NAMES:
		if only != "" and name != only:
			continue
		var msg = call(name)
		msg = "a script error" if msg == null else String(msg)
		print(("PASS " if msg == "" else "FAIL ") + name + ("" if msg == "" else ": " + msg))
		if msg != "":
			failed += 1
	print("ALL PASS" if failed == 0 else "FAILED %d" % failed)
	quit(0 if failed == 0 else 1)


func _made(picks) -> World:
	var w := World.new()
	w.found(defs, 5, "2026-12-30T00:00:00Z", true, {"pc": {"name": "Ysolde", "traits": picks}})
	return w


## A deed done `n` times, and the day turned.
func _live(w: World, deed: String, n: int) -> void:
	for i in n:
		Nature.add(w, defs, w.pc_entity(), deed)
	Nature.update(w, defs, w.pc_entity())


## The days gone by with nothing done (the points fade).
func _days(w: World, days: int) -> void:
	for d in days:
		w.time += Clock.DAY
		Nature._fade(w, defs, w.pc_entity(), Nature._state(w.pc_entity()))
		Nature.update(w, defs, w.pc_entity())


func picked_for_life() -> String:
	var w := _made(["solitary"])
	if Traits.of(defs, w.pc_entity()) != ["solitary"]:
		return "made solitary, they are %s" % [Traits.of(defs, w.pc_entity())]
	_live(w, "fight_stood", 12)
	if Traits.of(defs, w.pc_entity()) != ["solitary", "bold"]:
		return "the empty place should be earned: %s" % [Traits.of(defs, w.pc_entity())]
	w = Codec.from_dict(JSON.parse_string(Codec.to_json(Codec.to_dict(w, defs, "t"))), defs).world
	_days(w, 45)
	if not "solitary" in Traits.of(defs, w.pc_entity()):
		return "three seasons on, saved and opened, the one picked is gone: %s" % [Traits.of(defs, w.pc_entity())]
	_days(w, 200)
	if Traits.of(defs, w.pc_entity()) != ["solitary"]:
		return "long unproved, the earned one should fade and the picked one stay: %s" % [Traits.of(defs, w.pc_entity())]
	return ""


func none_one_or_two() -> String:
	if not Traits.of(defs, _made([]).pc_entity()).is_empty() or _made([]).pc_entity().ai.has(Nature.CHOSEN):
		return "none picked should start with none"
	var w := _made(["steady", "devout"])
	_live(w, "fight_stood", 20)
	if Traits.of(defs, w.pc_entity()) != ["steady", "devout"]:
		return "two picked, and a third came: %s" % [Traits.of(defs, w.pc_entity())]
	if Nature.standing(defs, w.pc_entity()).any(func(r): return not r.held):
		return "with both places picked, nothing is forming"
	for c in [[["bold", "steady", "devout"], ["bold", "steady"]], [["bold", "timid", "steady"], ["bold", "steady"]], [["caring", "greedy"], ["caring"]],
			[["greedy", "caring"], ["greedy"]], [["steady", "steady"], ["steady"]], [["no_such", 7, "lazy"], ["lazy"]], ["bold", []]]:
		if Nature.allowed(defs, c[0]) != c[1]:
			return "%s should make %s, not %s" % [c[0], c[1], Nature.allowed(defs, c[0])]
	return ""


func never_an_opposite() -> String:
	var w := _made(["solitary"])
	_live(w, "treated", 30)
	if Traits.of(defs, w.pc_entity()) != ["solitary"]:
		return "the solitary became %s" % [Traits.of(defs, w.pc_entity())]
	if Nature.standing(defs, w.pc_entity()).any(func(r): return r.id == "caring"):
		return "caring is shown forming in one who can never be"
	return ""


func a_newcomer_too() -> String:
	var w := _made([])
	var err := Commands.apply(w, defs, {"type": "new_character", "pc": {"name": "Corran", "traits": ["timid", "curious"]}})
	if err != "":
		return err
	var me = w.pc_entity()
	if me.name != "Corran" or Traits.of(defs, me) != ["timid", "curious"]:
		return "%s came as %s" % [me.name, Traits.of(defs, me)]
	err = Commands.apply(w, defs, {"type": "new_character", "pc": {"name": "Maren"}})
	if err != "":
		return err
	if Traits.of(defs, me) != ["timid", "curious"]:
		return "stepping back, %s became %s" % [me.name, Traits.of(defs, me)]
	return "" if Traits.of(defs, w.pc_entity()).is_empty() else "the next, made with none, has %s" % [Traits.of(defs, w.pc_entity())]


func each_is_explained() -> String:
	for t in Traits.list(defs):
		if String(t.get("you", "")).length() < 20:
			return "%s doesn't say what it does for the player" % t.id
	return ""
