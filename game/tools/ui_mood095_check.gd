extends SceneTree
## 0.95 (playtest: "Ylliel's mood bar seems to be stuck on HP for some reason"): the HUD's last chip
## is Mood unless the character is hurt, fighting, or near a hostile. "Hurt" read Strength below 10,
## so a character made with Strength 9 (Ylliel) showed HP for good. Strength lost in a fight is
## `wounds`; that is what counts now. On the real screen, headless:
##   godot --headless --path game --fixed-fps 60 --script res://tools/ui_mood095_check.gd
## Prints PASS/FAIL per step, then "ALL PASS" or "FAILED n". tests/test_ui_mood095.py runs it.

var m
var n := 0
var failed := 0


func _initialize() -> void:
	m = load("res://view/main.tscn").instantiate()
	root.add_child(m)


func check(name: String, ok: bool, why := "") -> void:
	print(("PASS " if ok else "FAIL ") + name + ("" if ok else ": " + why))
	if not ok:
		failed += 1


func _label() -> String:
	return String(m.hud._chips["_body"].name.text)


func _process(_delta: float) -> bool:
	n += 1
	if m.world == null:
		return false
	var w = m.world
	var pc = w.pc_entity()
	if n == 5:
		pc.attributes["strength"] = 9   # made that way, not hurt
		pc.wounds = 0
		pc.hp = pc.hp_max
		pc.injuries = []
		pc.conditions = []
		pc.health = 100.0
		return false
	if n == 12:
		check("a character made with Strength 9 and unhurt shows Mood", _label() == "Mood", _label())
		pc.attributes["strength"] = 8
		pc.wounds = 1   # a point of Strength lost in a fight
		return false
	if n == 20:
		check("Strength lost in a fight shows HP", _label().begins_with("HP"), _label())
		pc.attributes["strength"] = 9
		pc.wounds = 0
		return false
	if n == 28:
		check("healed, Mood again", _label() == "Mood", _label())
		print("ALL PASS" if failed == 0 else "FAILED %d" % failed)
		quit(0 if failed == 0 else 1)
		return true
	return false
