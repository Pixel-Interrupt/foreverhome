extends SceneTree
## Validates a data folder exactly as the game does at start-up.
##   godot --headless --path game --script res://tools/check_data.gd [-- --data /abs/dir]
## Prints every problem, then "OK ..." or "FAILED n problems"; exit code 1 on failure.

const Defs := preload("res://sim/defs/defs.gd")
const Args := preload("res://tools/args.gd")


func _initialize() -> void:
	var args := Args.parse()
	var defs := Defs.new()
	var ok := defs.load_dir(args.get("data", "res://data"))
	for e in defs.errors:
		print("ERROR " + e)
	if ok:
		print("OK %s fingerprint %s" % [JSON.stringify(defs.counts()), defs.fingerprint])
	else:
		print("FAILED %d problems" % defs.errors.size())
	quit(0 if ok else 1)
