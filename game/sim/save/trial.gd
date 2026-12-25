extends RefCounted
## 0.98 (npe_switch; the designer: "Try as a new player": put the current world aside, run a true first
## start (title, new world, character, dream, first-time cards) as often as wanted, then go back to it
## unchanged; each test run's logs kept apart). The files live beside the world's folder, in `base`
## (the folder holding user://world: the app's files/ on the phone):
##   world/              the world being played (Store's folder; its name is the world dir's own)
##   kept_world/         while a trial runs: the real world's folder, whole, renamed in one atomic step
##   kept_arena/         while a trial runs: the real world's Arena match log folder (arena/)
##   trials/<n>/         each trial put aside: world/ (its folder, whole), arena/ (its matches, if any),
##                       logs/ (copies of the game's log files written since it began), trial.json
##   trial.json          while a trial runs: when it began (unix seconds), to pick its logs
##   trial_journal.json  a switch under way: the renames it makes, in order (boot finishes it)
## A trial is on while kept_world/ exists. Nothing here ever writes into, removes, or overwrites
## kept_world/ (or the world folder it came from): every move is a rename that refuses to land on
## anything that exists, and the one removal (`_prune`: trials past the newest KEEP) is held to trials/.
## Crash safety: a switch writes its journal first, then renames; on the next start `recover`
## finishes it forward (each step is "move A to B if A is still there"), so a kill at any instant
## leaves the real world whole in world/ or kept_world/, never both and never neither. Seen flags: the
## first-time cards, hints and the dream's offer all live in the world (a new world has none seen);
## user://settings.cfg holds only the player's switches (sound, the realm, the name in green, the
## performance log), which are kept: a first start on this phone would find them the same.
## Ties and cost: the Store's own atomic rename and its three world file names, the boot's first-launch
## path (no world: the title, the new-world screens, the dream's offer) run as it is, the Arena's log
## folder, Godot's own log files. Cost: nothing while playing; a switch is a few renames and the
## copying of the log files (a few MB at most).

const KEPT := "kept_world"
const KEPT_ARENA := "kept_arena"
const ARENA := "arena"          # ArenaLog.DIR's folder (user://arena), beside the world's
const LOGS := "logs"            # project setting debug/file_logging: user://logs/godot.log (+ rotated)
const TRIALS := "trials"
const NOW := "trial.json"
const JOURNAL := "trial_journal.json"
const KEEP := 5                 # trials kept for their logs (the newest; older ones are only test runs)
const WORLD_FILES := ["world.json", "world.json.tmp", "world.prev.json"]   # Store's MAIN, TMP, PREV


## The world folder the game uses: `-- --world-dir DIR` (the checks), else user://world, made absolute.
static func world_dir_of_args() -> String:
	var a := OS.get_cmdline_user_args()
	var i := a.find("--world-dir")
	return ProjectSettings.globalize_path(a[i + 1] if i >= 0 and i + 1 < a.size() else "user://world")


static func base_of(world_dir: String) -> String:
	return world_dir.simplify_path().get_base_dir()


static func _name_of(world_dir: String) -> String:
	return world_dir.simplify_path().get_file()


## Whether a trial is on: the real world is kept aside.
static func active(world_dir: String) -> bool:
	return DirAccess.dir_exists_absolute(base_of(world_dir).path_join(KEPT))


## Whether a switch is still to be finished (its journal is there).
static func pending(world_dir: String) -> bool:
	return FileAccess.file_exists(base_of(world_dir).path_join(JOURNAL))


static func has_world(dir: String) -> bool:
	for n in WORLD_FILES:
		if FileAccess.file_exists(dir.path_join(n)):
			return true
	return false


## The trials kept, oldest first: [n, ...].
static func trials(world_dir: String) -> Array:
	var out := []
	var d := DirAccess.open(base_of(world_dir).path_join(TRIALS))
	if d == null:
		return out
	for n in d.get_directories():
		if String(n).is_valid_int():
			out.append(int(n))
	out.sort()
	return out


static func _next_number(world_dir: String) -> int:
	var t := trials(world_dir)
	return (int(t[-1]) + 1) if not t.is_empty() else 1


## Puts the world aside and leaves the world folder empty for a first start. From the real world: it
## becomes kept_world/ (and the Arena's log kept_arena/). From inside a trial: the trial goes to
## trials/<n>/ with its logs, and the kept world is not touched. "" or why not (nothing moved then).
static func begin(world_dir: String) -> String:
	var base := base_of(world_dir)
	var why := recover(world_dir)
	if why != "" and pending(world_dir):
		return why
	var wname := _name_of(world_dir)
	var steps := []
	if active(world_dir):
		var n := _next_number(world_dir)
		_set_aside_logs(world_dir, n)
		steps = [[wname, "%s/%d/world" % [TRIALS, n]], [ARENA, "%s/%d/%s" % [TRIALS, n, ARENA]]]
	else:
		if not has_world(world_dir):
			return "There is no world here to keep."
		if DirAccess.dir_exists_absolute(base.path_join(KEPT_ARENA)):
			return "An old kept Arena log is in the way; nothing was moved."
		steps = [[wname, KEPT], [ARENA, KEPT_ARENA]]
	why = _run(base, "begin", steps)
	if why != "":
		return why
	_write(base.path_join(NOW), JSON.stringify({"began": int(Time.get_unix_time_from_system()), "began_utc": Time.get_datetime_string_from_system(true) + "Z"}))
	_prune(world_dir)
	return ""


## Back to the real world: the trial (whatever is in the world folder, even nothing) goes to
## trials/<n>/ with its logs, then kept_world/ becomes the world folder again, exactly as it was.
## "" or why not (nothing moved then, unless the journal says what is left for the next start).
static func back(world_dir: String) -> String:
	var base := base_of(world_dir)
	var why := recover(world_dir)
	if why != "" and pending(world_dir):
		return why
	if not active(world_dir):
		return "No world is kept aside."
	if not has_world(base.path_join(KEPT)):
		return "The kept world's files aren't there; nothing was moved."
	var wname := _name_of(world_dir)
	var n := _next_number(world_dir)
	_set_aside_logs(world_dir, n)
	why = _run(base, "back", [[wname, "%s/%d/world" % [TRIALS, n]], [ARENA, "%s/%d/%s" % [TRIALS, n, ARENA]], [KEPT, wname], [KEPT_ARENA, ARENA]])
	if why != "":
		return why
	_prune(world_dir)
	return ""


## On start, before the world is opened: a switch the app was killed in the middle of, finished.
## What was done ("" if nothing was pending), or why it couldn't be (the journal stays for next time).
static func recover(world_dir: String) -> String:
	var base := base_of(world_dir)
	var jp := base.path_join(JOURNAL)
	if not FileAccess.file_exists(jp):
		return ""
	var parser := JSON.new()
	var j = parser.data if parser.parse(FileAccess.get_file_as_string(jp)) == OK else null
	if typeof(j) != TYPE_DICTIONARY or typeof(j.get("steps")) != TYPE_ARRAY or not _steps_ours(world_dir, j):
		DirAccess.rename_absolute(jp, jp + ".bad")   # (unreadable, or not steps `_run` writes: set aside, never acted on)
		return "a switch's journal couldn't be read; it was set aside"
	for st in j.steps:
		var err := _step(base, st)
		if err != OK:
			return "a switch couldn't be finished (%s → %s: %s); it will be tried again" % [st[0], st[1], error_string(err)]
	DirAccess.remove_absolute(jp)
	if String(j.get("op", "")) == "back":
		DirAccess.remove_absolute(base.path_join(NOW))
	elif not FileAccess.file_exists(base.path_join(NOW)):
		_write(base.path_join(NOW), JSON.stringify({"began": int(Time.get_unix_time_from_system())}))
	return "a switch (%s) left half-done was finished" % String(j.get("op", "?"))


## 1.1 (import_paths; Appsec's review): only a journal of the moves `begin` and `back` make is obeyed:
## its op one of theirs, and every step two of the names they use (the world folder's own, the kept
## world and Arena, the Arena, and a trial's world or Arena). Anything else came from somewhere else.
static func _steps_ours(world_dir: String, j: Dictionary) -> bool:
	if not String(j.get("op", "")) in ["begin", "back"]:
		return false
	var names := [_name_of(world_dir), KEPT, KEPT_ARENA, ARENA]
	var trial := RegEx.create_from_string("^%s/[0-9]{1,6}/(world|%s)$" % [TRIALS, ARENA])
	for st in j.steps:
		if typeof(st) != TYPE_ARRAY or st.size() != 2:
			return false
		for n in st:
			if typeof(n) != TYPE_STRING or not (n in names or trial.search(n)):
				return false
	return true


# --- the moves -------------------------------------------------------------------------------------

## The journal written, then each step in order. A step that fails undoes those done (newest first);
## if that can't be done either, the journal stays and the next start finishes the switch forward.
static func _run(base: String, op: String, steps: Array) -> String:
	var jp := base.path_join(JOURNAL)
	if _write(jp, JSON.stringify({"op": op, "steps": steps, "utc": Time.get_datetime_string_from_system(true) + "Z"})) != OK:
		return "Couldn't write down the switch; nothing was moved."
	for i in steps.size():
		var err := _step(base, steps[i])
		if err == OK:
			continue
		var undone := true
		for k in range(i - 1, -1, -1):
			if _step(base, [steps[k][1], steps[k][0]]) != OK:
				undone = false
				break
		if undone:
			DirAccess.remove_absolute(jp)
			return "Couldn't move %s (%s); nothing was changed." % [steps[i][0], error_string(err)]
		return "Couldn't move %s (%s); restart the game to finish." % [steps[i][0], error_string(err)]
	DirAccess.remove_absolute(jp)
	if op == "back":
		DirAccess.remove_absolute(base.path_join(NOW))
	return ""


## One move, `from` to `to` (names under `base`): done already or nothing to move (no `from`) is OK;
## never onto something that exists, unless `from` is an empty folder (a world folder the game made
## again before the move: let go).
static func _step(base: String, st: Array) -> Error:
	var f := base.path_join(String(st[0]))
	var t := base.path_join(String(st[1]))
	var f_dir := DirAccess.dir_exists_absolute(f)
	if not f_dir and not FileAccess.file_exists(f):
		return OK
	if DirAccess.dir_exists_absolute(t) or FileAccess.file_exists(t):
		if f_dir and _empty(f):
			return DirAccess.remove_absolute(f)
		return ERR_ALREADY_EXISTS
	DirAccess.make_dir_recursive_absolute(t.get_base_dir())
	return DirAccess.rename_absolute(f, t)


static func _empty(dir: String) -> bool:
	var d := DirAccess.open(dir)
	if d == null:
		return false
	d.include_hidden = true
	return d.get_files().is_empty() and d.get_directories().is_empty()


## A file written whole: to .tmp, then renamed into place (atomic).
static func _write(path: String, text: String) -> Error:
	var tmp := path + ".tmp"
	var f := FileAccess.open(tmp, FileAccess.WRITE)
	if f == null:
		return FileAccess.get_open_error()
	f.store_string(text)
	f.flush()
	var err := f.get_error()
	f.close()
	if err != OK:
		return err
	return DirAccess.rename_absolute(tmp, path)


## The game's log files written since the trial began, copied into trials/<n>/logs/ (the engine keeps
## godot.log open, so it is copied, not moved), and trials/<n>/trial.json: when it began and ended.
static func _set_aside_logs(world_dir: String, n: int) -> void:
	var base := base_of(world_dir)
	var to := base.path_join("%s/%d" % [TRIALS, n])
	DirAccess.make_dir_recursive_absolute(to.path_join(LOGS))
	var began := 0
	var now_text := FileAccess.get_file_as_string(base.path_join(NOW)) if FileAccess.file_exists(base.path_join(NOW)) else ""
	var now = JSON.parse_string(now_text) if now_text != "" else null
	if typeof(now) == TYPE_DICTIONARY:
		began = int(now.get("began", 0))
	var src := base.path_join(LOGS)
	var d := DirAccess.open(src)
	if d != null:
		for fname in d.get_files():
			if not String(fname).ends_with(".log"):
				continue
			if began > 0 and FileAccess.get_modified_time(src.path_join(fname)) + 2 < began:
				continue   # (written before the trial began)
			DirAccess.copy_absolute(src.path_join(fname), to.path_join(LOGS).path_join(fname))
	var meta := {"trial": n, "began": began, "ended": int(Time.get_unix_time_from_system()), "ended_utc": Time.get_datetime_string_from_system(true) + "Z"}
	if typeof(now) == TYPE_DICTIONARY and now.has("began_utc"):
		meta["began_utc"] = now.began_utc
	_write(to.path_join(NOW), JSON.stringify(meta, "  "))


## Trials past the newest KEEP removed (their folders only: test runs, never the kept world).
static func _prune(world_dir: String) -> void:
	var t := trials(world_dir)
	var root := base_of(world_dir).path_join(TRIALS)
	while t.size() > KEEP:
		_remove_tree(root, root.path_join(str(t.pop_front())))


static func _remove_tree(root: String, dir: String) -> void:
	if not dir.begins_with(root + "/") or dir.get_base_dir() == "" or KEPT in dir.substr(root.length()):
		return   # (held to trials/: nothing else is ever removed)
	var d := DirAccess.open(dir)
	if d == null:
		return
	d.include_hidden = true
	for f in d.get_files():
		DirAccess.remove_absolute(dir.path_join(f))
	for sub in d.get_directories():
		_remove_tree(root, dir.path_join(sub))
	DirAccess.remove_absolute(dir)
