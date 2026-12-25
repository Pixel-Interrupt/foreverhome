extends SceneTree
## Loads every script and says which don't compile. Runs first in run_tests.py, since a
## check script whose game scripts don't compile can hang rather than fail.
##   godot --headless --path game --script res://tools/compile_check.gd


func _initialize() -> void:
	var bad := []
	var files := []
	for dir in ["res://sim", "res://view", "res://tools"]:
		_collect(dir, files)
	for f: String in files:
		var s = load(f)
		if s == null or not s.can_instantiate():
			bad.append(f)
	if bad.is_empty():
		print("%d scripts compile\nOK" % files.size())
	else:
		print("DON'T COMPILE: " + ", ".join(bad))
	quit(1 if not bad.is_empty() else 0)


func _collect(dir: String, out: Array) -> void:
	for f in DirAccess.get_files_at(dir):
		if f.ends_with(".gd"):
			out.append(dir.path_join(f))
	for d in DirAccess.get_directories_at(dir):
		_collect(dir.path_join(d), out)
