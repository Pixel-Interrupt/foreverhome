extends SceneTree
## 1.3: who comes into a fight the player starts.
## - dog_joins_fights (the designer: "I've never seen my companion dog go after anyone in combat"):
##   a companion within Companion.CLOSE of its keeper goes for whatever is fighting them, in a fight
##   they started too (before, only when they were set upon: Combat._call_allies); never after
##   prey running off, and not from further off.
## - protect_aids (the designer: "let's make the cheap optional extension about protect"): a villager
##   on Protect goes to the help of a friend set upon within Combat.AID_REACH, as Defensive did, out
##   where no foe of their own is near (a boar turned on the player in the woods).
## tests/test_allies130.py runs it.
##   godot --headless --path game --script res://tools/check_allies130.gd -- [--only name]

const Defs := preload("res://sim/defs/defs.gd")
const World := preload("res://sim/state/world.gd")
const Companion := preload("res://sim/systems/companion.gd")
const Animals := preload("res://sim/systems/animals.gd")
const Inventory := preload("res://sim/systems/inventory.gd")
const Commands := preload("res://sim/core/commands.gd")
const Combat := preload("res://sim/systems/combat.gd")
const Places := preload("res://sim/systems/places.gd")
const Invariants := preload("res://sim/systems/invariants.gd")
const Duel := preload("res://tools/duel_lib.gd")
const Args := preload("res://tools/args.gd")

var defs: Defs


func _initialize() -> void:
	defs = Defs.new()
	if not defs.load_dir("res://data"):
		print("data errors")
		quit(1)
		return
	var only := String(Args.parse().get("only", ""))
	var failed := 0
	for name in ["a_companion_joins_a_fight_you_start", "a_companion_leaves_running_prey_be",
			"a_companion_too_far_off_stays_out", "protect_goes_to_a_friend_set_upon",
			"aggressive_still_doesnt"]:
		if only != "" and name != only:
			continue
		var msg: String = call(name)
		print(("PASS " if msg == "" else "FAIL ") + name + ("" if msg == "" else ": " + msg))
		if msg != "":
			failed += 1
	print("ALL PASS" if failed == 0 else "FAILED %d" % failed)
	quit(0 if failed == 0 else 1)


func _free(w: World, at: Vector2i, near := 3) -> Vector2i:
	for r in near + 1:
		for dy in range(-r, r + 1):
			for dx in range(-r, r + 1):
				var t := at + Vector2i(dx, dy)
				if w.map.walkable(t) and w.structure_at(t) == null and not w.entity_ids().any(func(id): return w.entities[id].pos == t):
					return t
	return Vector2i(-1, -1)


## A world with the player out in the woods; with a companion dog `dog_off` tiles away (-1: none).
func _setup(dog_off := 1) -> Dictionary:
	var w := World.new()
	w.found(defs, 7, "2026-06-01T00:00:00Z")
	w._defs = defs
	var pc := w.pc_entity()
	var out := {"w": w, "pc": pc, "dog": null}
	if dog_off >= 0:
		var dog = Animals.spawn_at(w, defs, "dog", _free(w, pc.pos + Vector2i(2, 0)))
		Inventory.add(pc.inventory, "dried_meat", 10)
		w.ledger_change("dried_meat", 10)
		for i in 4:
			dog.pos = _free(w, pc.pos + Vector2i(2, 0))
			var why := Commands.apply(w, defs, {"type": "toss_food", "target": dog.id})
			if why != "":
				out["why"] = why
				return out
			w.time += Companion.FEED_REST
		if Companion.keeper(w, dog) != pc:
			out["why"] = "the dog didn't take the player as its keeper"
			return out
		out.dog = dog
	var at := Duel.wild_tile(w, pc.pos, 14, 5)
	pc.pos = at
	if out.dog != null:
		out.dog.pos = _free(w, at + Vector2i(dog_off, 0))
	return out


## The player sets on a boar beside them, and it turns on them (at bay).
func _boar_fight(w: World, pc) -> Variant:
	var boar = Animals.spawn_at(w, defs, "boar", _free(w, pc.pos + Vector2i(-1, 0), 1))
	if boar == null or Combat.dist(boar.pos, pc.pos) > 1:
		return null
	Combat.engage(w, defs, pc, boar)
	Combat._set_target(w, boar, pc)   # (its round's answer: it turns at bay on whoever is at it)
	return boar


func a_companion_joins_a_fight_you_start() -> String:
	var s := _setup(1)
	if s.has("why"):
		return s.why
	var w: World = s.w
	var boar = _boar_fight(w, s.pc)
	if boar == null:
		return "no boar beside the player"
	if not s.dog.combat.is_empty():
		return "the dog went in when the fight began (%s): the check is of its own turn" % [s.dog.combat]
	Animals.ai_tick(w, defs, s.dog)
	if int(s.dog.combat.get("target", -1)) != boar.id:
		return "the dog close by goes for the boar fighting its keeper (%s)" % [s.dog.combat]
	var p := Invariants.check(w, defs)
	return "" if p.is_empty() else "%s" % [p]


func a_companion_leaves_running_prey_be() -> String:
	var s := _setup(1)
	if s.has("why"):
		return s.why
	var w: World = s.w
	var deer = Animals.spawn_at(w, defs, "deer", _free(w, s.pc.pos + Vector2i(-2, 0), 1))
	if deer == null:
		return "no deer"
	Combat.engage(w, defs, s.pc, deer)
	deer.combat["flight"] = true   # (prey runs)
	Animals.ai_tick(w, defs, s.dog)
	if not s.dog.combat.is_empty():
		return "the dog doesn't chase prey running off (%s)" % [s.dog.combat]
	return ""


func a_companion_too_far_off_stays_out() -> String:
	var s := _setup(Companion.CLOSE + 4)
	if s.has("why"):
		return s.why
	var w: World = s.w
	if Combat.dist(s.dog.pos, s.pc.pos) <= Companion.CLOSE:
		return "no room to set the dog far off"
	var boar = _boar_fight(w, s.pc)
	if boar == null:
		return "no boar beside the player"
	Animals.ai_tick(w, defs, s.dog)
	if not s.dog.combat.is_empty():
		return "a dog %d tiles off doesn't run into its keeper's fight (%s)" % [Combat.dist(s.dog.pos, s.pc.pos), s.dog.combat]
	return ""


## A housemate armed, on `intent`, four tiles from the player fighting a boar in the woods.
func _friend_watches(intent: String) -> String:
	var s := _setup(-1)
	var w: World = s.w
	var pc = s.pc
	var h = null
	for m in Places.members(w, Places.home_id(w, pc)):
		if m != pc:
			h = m
			break
	if h == null:
		return "no housemate"
	h.pos = _free(w, pc.pos + Vector2i(4, 0))
	h.action = null
	Inventory.add(h.inventory, "club", 1)
	w.ledger_change("club", 1)
	h.stance = {"intent": intent, "method": "melee"}
	var boar = _boar_fight(w, pc)
	if boar == null:
		return "no boar beside the player"
	if not h.combat.is_empty():
		return "the housemate was called in at once (%s): the check is of their own look" % [h.combat]
	Combat.watch(w, defs, h, Combat.threats(w))
	if int(h.combat.get("target", -1)) != boar.id or not h.combat.has("aid"):
		return "joined=no (%s)" % [h.combat]
	return "joined=yes"


func protect_goes_to_a_friend_set_upon() -> String:
	for intent in ["protect", "defensive"]:
		var r := _friend_watches(intent)
		if r != "joined=yes":
			return "a housemate on %s goes to the help of the player set upon by a boar: %s" % [intent, r]
	return ""


func aggressive_still_doesnt() -> String:
	# (unchanged: Aggressive goes for foes of its own, and a boar on a friend out in the woods isn't one)
	var r := _friend_watches("aggressive")
	return "" if r.begins_with("joined=no") else "Aggressive isn't asked to: %s" % r
