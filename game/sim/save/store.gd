extends RefCounted
## The one world on this device, kept in a folder (user://world on the phone).
##
## Forward-only: there is no list of saves to go back to. A save writes world.json.tmp,
## then moves world.json to world.prev.json and the new file into place. Renames are
## atomic, so an app killed at any instant leaves at least one complete file, and loading
## takes the newest complete one (highest save_seq). world.prev.json only exists so a
## damaged world.json can't lose the homestead; the player never chooses between them.
##
## 0.79 (Here Be Dragons, systems/atlas.gd): the world is many maps, and this folder holds them:
## - world.json (+ .tmp, .prev): the live map, saved often, as before. Its `cell` says where it lies.
## - atlas.json (+ .tmp, .prev): the cylinder: every map's summary, which is live, the player's home
##   map, the ids handed out, a band sent home waiting for its map (`arrivals`). Small; written
##   (before world.json, by the same save) only when it has changed.
## - maps/<c>_<r>.json (+ .tmp, .prev): each frozen map, written once when it is left
##   (`freeze_map`), read when it is gone back to (`load_map`).
## Each is a triple committed as world.json always was (tmp, then main -> prev, then tmp -> main)
## and read newest complete first. Crossing writes the map left, then the atlas, then world.json:
## world.json is the commit point. Whatever world.json says is live is live (`_reconcile`): a frozen
## file of the live map is ignored, a map the atlas calls built with no file of its own is a summary
## again, and a band sent home that world.json still holds is not sent twice. `save_seq` never goes
## back across world.json's triple, whichever map is in it (`_seq`).

const Codec := preload("res://sim/save/codec.gd")
const Migrate := preload("res://sim/save/migrate.gd")
const Snapshot := preload("res://sim/save/snapshot.gd")   # 0.49: the autosave's snapshot a slice at a time

const MAIN := "world.json"
const TMP := "world.json.tmp"
const PREV := "world.prev.json"
const ATLAS := "atlas.json"      # 0.79: the cylinder
const ATLAS_FORMAT := "foreverhome-atlas"
const MAPS := "maps"             # 0.79: the frozen maps, <c>_<r>.json each

var _seq := 0                    # 0.79: the highest save_seq world.json's triple has held (a map made live never goes back past it)
var _atlas_text := ""            # 0.79: the atlas as last written (written again only when it differs)
var _atlas_seq := 0

var dir := ""
var last_write_ms := 0.0
var last_bytes := 0
var last_error := OK

# Background writing (save_async): the world is turned into text on the calling thread,
# which is quick, and the file work happens on a worker. On the phone the file work is
# ~24 ms however small the file, too long to do between frames while time runs.
var _task := -1
var _pending = null       # the newest snapshot waiting for the worker; older ones are skipped
var _done_ms := 0.0       # written by the worker, read after it finishes
var _done_bytes := 0
var _done_error := OK


func _init(p_dir: String) -> void:
	dir = ProjectSettings.globalize_path(p_dir)
	DirAccess.make_dir_recursive_absolute(dir)
	_undo_import()   # 1.5: one the app was killed in the middle of


func has_world() -> bool:
	for n in [MAIN, TMP, PREV]:
		if FileAccess.file_exists(dir.path_join(n)):
			return true
	return false


## 0.66: a world made for an Arena bout (World.arena set): nothing writes it to disk.
static func is_arena(w) -> bool:
	return w != null and "arena" in w and not w.arena.is_empty()


## 0.84 (dream): the tutorial dream's world (World.dreaming set): nothing writes it to disk either.
static func is_dream(w) -> bool:
	return w != null and "dreaming" in w and not w.dreaming.is_empty()


## Saves the world as the next step forward, now. OK, or the error (the old files stay
## intact). Waits for any background save first, so saves land in order.
func save(w, defs, game_version: String) -> Error:
	if is_arena(w) or is_dream(w):
		return ERR_UNAVAILABLE   # 0.66: an Arena's world is never saved (systems/arena.gd); 0.84: nor a dream (systems/dreaming.gd)
	flush()
	var was_seq: int = w.save_seq
	w.save_seq = maxi(w.save_seq, _seq) + 1
	var text := Codec.to_json(Codec.to_dict(w, defs, game_version))
	var t0 := Time.get_ticks_usec()
	var err := _write_atlas(atlas_doc(w))
	if err == OK:
		err = _fault()
	if err == OK:
		err = _commit(text)
	if err != OK:
		w.save_seq = was_seq
		last_error = err
		return err
	_seq = w.save_seq
	last_write_ms = (Time.get_ticks_usec() - t0) / 1000.0
	last_bytes = text.length()
	last_error = OK
	return OK


## Saves in the background: returns at once. Call poll() every frame, and flush() before
## the app may be killed. If a save is still being written, this one waits its turn, and
## a newer save replaces one that is still waiting.
## 0.49 `sliced`: the snapshot is taken a slice at a time by `poll(budget)` over the next frames
## (sim/save/snapshot.gd), while the world stands still: the caller must `finish_snapshot()`
## (or `flush()`) before anything changes the world. One under way is finished first.
func save_async(w, defs, game_version: String, sliced := false) -> void:
	if is_arena(w) or is_dream(w):
		return   # 0.66: an Arena's world is never saved (0.84: nor a dream)
	finish_snapshot()
	w.save_seq = maxi(w.save_seq, _seq) + 1
	_seq = w.save_seq
	_atlas_pending = atlas_doc(w)   # 0.79: the cylinder as it stands, written first by the worker when it has changed
	if sliced:
		_snap = Snapshot.new(w, defs, game_version)
		return
	# 0.28: only the snapshot is taken here (a deep copy: nothing in it is the world's own).
	# Turning it into text, the larger half of a save's 120 to 145 ms on the phone, is the
	# worker's job with the writing.
	_hand_over(Codec.to_dict(w, defs, game_version, true))


var _snap = null          # 0.49: a sliced snapshot under way (Snapshot), or null
var snapshots_taken_whole := 0   # 0.49: sliced snapshots the guard had to take afresh (the world changed under one)


var _atlas_pending = null   # 0.79: the atlas document taken with the snapshot, or null

func _hand_over(snap: Dictionary) -> void:
	if _atlas_pending != null:
		snap = {"world": snap, "atlas": _atlas_pending}
		_atlas_pending = null
	if _task >= 0:
		_pending = snap
	else:
		_start(snap)


## Whether a sliced snapshot is under way.
func snapshotting() -> bool:
	return _snap != null


## The sliced snapshot under way, taken to its end now and handed to the worker.
func finish_snapshot() -> void:
	if _snap != null:
		_snap.step(-1)
		_snapshot_done()


## 0.79: the sliced snapshot under way let go, unfinished (nothing is written of it; the caller
## keeps the world marked unsaved). Its save_seq stays used: the next save's is higher.
func drop_snapshot() -> void:
	_snap = null
	_atlas_pending = null   # (0.80: its atlas goes with it; the next save takes the cylinder afresh)
	snapshots_dropped += 1


var snapshots_dropped := 0   # 0.79 (for the tools)


func _snapshot_done() -> void:
	if _snap.taken_whole:
		snapshots_taken_whole += 1
		print("save: the world changed under a sliced snapshot; it was taken whole")
	var d: Dictionary = _snap.out
	_snap = null
	_hand_over(d)


func busy() -> bool:
	return _snap != null or _task >= 0 or _pending != null


## Collects a finished background save and starts the next waiting one; with `budget_usec`
## (0.49), takes a sliced snapshot under way that much further first.
func poll(budget_usec := -1) -> void:
	if _snap != null and budget_usec >= 0 and _snap.step(budget_usec):
		_snapshot_done()
	if _task >= 0 and WorkerThreadPool.is_task_completed(_task):
		_finish()
		if _pending != null:
			var next = _pending
			_pending = null
			_start(next)


## Blocks until every save asked for is on disk.
func flush() -> void:
	finish_snapshot()
	if _task >= 0:
		_finish()
	if _pending != null:
		_work(_pending)
		_pending = null
		_collect()


func _start(what) -> void:
	_task = WorkerThreadPool.add_task(_work.bind(what), false, "save world")


func _finish() -> void:
	WorkerThreadPool.wait_for_task_completion(_task)
	_task = -1
	_collect()


func _collect() -> void:
	last_error = _done_error
	if _done_error == OK:
		last_write_ms = _done_ms
		last_bytes = _done_bytes


## Runs on the worker thread: the snapshot made into text (or text as given), the file
## work, and only these three result fields.
func _work(what) -> void:
	var t0 := Time.get_ticks_usec()
	var atlas_err := OK
	if what is Dictionary and what.has("atlas") and what.has("world") and not what.has("format"):
		atlas_err = _write_atlas(what.atlas)   # 0.79: the cylinder before the map (world.json is the commit point)
		what = what.world
	if what is Dictionary and what.get("opinions") is Dictionary:
		what["opinions"] = Codec.opinion_rows(what.opinions)   # 0.47: an autosave's opinions are listed here (Codec.to_dict)
		what.bonds.sort_custom(func(a, b): return a.id < b.id)   # 0.49: and its bonds sorted (a sliced snapshot leaves them; to_dict's are sorted already)
	var text: String = what if what is String else Codec.to_json(what)
	_done_error = _commit(text) if atlas_err == OK else atlas_err
	_done_ms = (Time.get_ticks_usec() - t0) / 1000.0
	_done_bytes = text.length()


## tmp, then world.json -> world.prev.json, then tmp -> world.json.
func _commit(text: String) -> Error:
	return commit_to(dir.path_join(MAIN), text)


## 0.79: any triple (world.json, atlas.json, a frozen map): `main`.tmp, then main -> its .prev, then
## the tmp -> main. Renames are atomic: at least one complete file at every instant.
static func commit_to(main: String, text: String) -> Error:
	var tmp := main + ".tmp"
	var prev := prev_of(main)
	var err := write_text(tmp, text)
	if err == OK and FileAccess.file_exists(main):
		err = DirAccess.rename_absolute(main, prev)
	if err == OK:
		err = DirAccess.rename_absolute(tmp, main)
	return err


## "world.json" -> "world.prev.json" (the form every triple keeps).
static func prev_of(main: String) -> String:
	return main.get_basename() + ".prev." + main.get_extension()


## The triple's files that exist, main first: [main, tmp, prev].
static func triple(main: String) -> Array:
	return [main, main + ".tmp", prev_of(main)].filter(func(p): return FileAccess.file_exists(p))


## {"world": World or null, "fatal": "", "problems": [], "source": ""}.
## No files: world null, fatal "" (found a new one). Files but none readable, or a world
## from a newer build: `fatal` says why, and nothing may be written over them.
func load_world(defs) -> Dictionary:
	flush()
	var best := {}
	var notes := []
	for n in [MAIN, TMP, PREV]:
		var path := dir.path_join(n)
		if not FileAccess.file_exists(path):
			continue
		var r := read_world_file(path, defs)
		if r.newer:
			return {"world": null, "fatal": r.error, "problems": [], "source": n}
		if r.world == null:
			notes.append("%s: %s" % [n, r.error])
		else:
			_seq = maxi(_seq, int(r.world.save_seq))
			if best.is_empty() or r.world.save_seq > best.world.save_seq:
				best = r
				best.source = n
	if best.is_empty():
		var why := "" if notes.is_empty() else "The world files can't be read, so nothing will be written over them.\n" + "\n".join(notes)
		return {"world": null, "fatal": why, "problems": [], "source": ""}
	best.problems.append_array(notes)
	_attach_atlas(best.world, defs, best.problems)
	return {"world": best.world, "fatal": "", "problems": best.problems, "source": best.source}


## Reads any world document (a save or an export) and brings it up to date.
## {"world", "error", "problems", "newer", "doc"}
static func read_world_file(path: String, defs) -> Dictionary:
	var out := {"world": null, "error": "", "problems": [], "newer": false, "doc": {}}
	var text := FileAccess.get_file_as_string(path)
	if text == "":
		out.error = "empty or unreadable (%s)" % error_string(FileAccess.get_open_error())
		return out
	var json := JSON.new()
	if json.parse(text) != OK:
		out.error = "not valid JSON (line %d: %s)" % [json.get_error_line(), json.get_error_message()]
		return out
	var d = json.data
	if not d is Dictionary or d.get("format") != Codec.FORMAT:
		out.error = "not a Foreverhome world"
		return out
	if Migrate.is_newer(d):
		out.newer = true
		out.error = Migrate.newer_message(int(d.format_version))
		return out
	var m := Migrate.run(d)
	if m != "":
		out.error = m
		return out
	var r := Codec.from_dict(d, defs)
	out.world = r.world
	out.error = r.error
	out.problems = r.problems
	out.doc = d
	out["maps"] = {}
	if r.world != null and d.get("atlas") is Dictionary:   # 0.79: an export carries the whole world (Export.build)
		if d.get("maps") is Dictionary:
			var bad := maps_refusal(d.maps, d.atlas)
			if bad != "":
				out.world = null
				out.error = bad
				return out
			out.maps = d.maps
		r.world.atlas = atlas_from(d.atlas)
	return out


## 1.1 (import_paths; Appsec's review): a world file's other maps become files under maps/, named by
## their keys, so a key must be a map's own ("3,-1") and one its atlas lists, and each map a world
## document: anything else (a key climbing out of the folder, a value that isn't a world) refuses the
## whole file before anything is written. "" when they are all sound.
static func maps_refusal(maps: Dictionary, atlas: Dictionary) -> String:
	var known = atlas.get("maps", {})
	for k in maps:
		if not k is String or not _MAP_KEY.search(k) or String(k) != String(k).strip_edges():
			return "not a Foreverhome world (a map in it has a bad name)"
		if not known is Dictionary or not known.has(k):
			return "not a Foreverhome world (a map in it isn't on its world map)"
		var m = maps[k]
		if not m is Dictionary or m.get("format") != Codec.FORMAT:
			return "not a Foreverhome world (a map in it isn't a world)"
	return ""


static var _MAP_KEY: RegEx = RegEx.create_from_string("^-?[0-9]{1,4},-?[0-9]{1,4}$")


## Replaces the world with an imported one. The current world is exported to
## backups/ first, and the import is saved as the next step forward (so it wins on load).
var imported_maps := {}   # 0.79: an import's frozen maps (key -> document), set by the caller from read_world_file's `maps`

## 1.5 (import_swap): all or nothing. The file's other maps are written in full to import.new/ first; then
## every file of the world here moves to import.old/ (renames), the new maps and the imported world go in,
## and one rename of import.old/ into backups/ makes it so. A failure at any step, or the app killed at
## any instant, puts back exactly what was here (`_undo_import`: at once, or as the next Store opens).
func replace_with(imported, current, defs, game_version: String, export_text: String) -> Error:
	flush()
	var stamp := Time.get_datetime_string_from_system(true).replace(":", "")
	var bdir := dir.path_join("backups")
	DirAccess.make_dir_recursive_absolute(bdir)
	if current != null:
		var err := _fault()
		if err == OK:
			err = write_text(bdir.path_join("before-import-%s.json" % stamp), export_text)
		if err != OK:
			return err
		imported.save_seq = maxi(imported.save_seq, current.save_seq)
	var was_text := _atlas_text
	var was_atlas_seq := _atlas_seq
	var err := _swap_in(imported, defs, game_version)
	if err == OK:
		err = _fault()
	if err == OK:   # the one rename that makes it so
		err = DirAccess.rename_absolute(dir.path_join(IMPORT_OLD), bdir.path_join("replaced-%s-%d" % [stamp, Time.get_ticks_msec()]))
	if err != OK:
		_atlas_text = was_text
		_atlas_seq = was_atlas_seq
		if not fault_kills:
			_undo_import()
		return err
	_remove_tree(dir.path_join(IMPORT_NEW))
	imported_maps = {}
	return OK


const IMPORT_NEW := "import.new"   # an import's other maps, written before anything here is touched
const IMPORT_OLD := "import.old"   # the world being replaced, until the import is whole
const IMPORT_MOVED := "moved"      # (in import.old/: all of the old world is in it, so what stands outside is the import's)


func _world_files() -> Array:
	return triple(dir.path_join(MAIN)) + triple(dir.path_join(ATLAS))


func _swap_in(imported, defs, game_version: String) -> Error:
	var fresh := dir.path_join(IMPORT_NEW)
	var old := dir.path_join(IMPORT_OLD)
	_remove_tree(fresh)
	var err := DirAccess.make_dir_recursive_absolute(fresh)
	for k in imported_maps:
		if err == OK:
			err = _fault()
		if err == OK:
			err = write_text(fresh.path_join(map_file(String(k))), Codec.to_json(imported_maps[k]))
	if err == OK:
		err = DirAccess.make_dir_recursive_absolute(old)
	for p in _world_files():
		if err == OK:
			err = _fault()
		if err == OK:
			err = DirAccess.rename_absolute(p, old.path_join(p.get_file()))
	var mdir := dir.path_join(MAPS)
	if err == OK:
		err = _fault()
	if err == OK and DirAccess.dir_exists_absolute(mdir):
		err = DirAccess.rename_absolute(mdir, old.path_join(MAPS))
	if err == OK:
		err = _fault()
	if err == OK:
		err = write_text(old.path_join(IMPORT_MOVED), "1")
	if err == OK:
		err = _fault()
	if err == OK:
		err = DirAccess.rename_absolute(fresh, mdir)
	if err != OK:
		return err
	_atlas_text = ""
	if imported.cell != "":
		if imported.atlas.is_empty():
			Lazy.l(ATLAS_SCRIPT).ensure(imported, defs)
		_reconcile(imported, [])
		Lazy.l(ATLAS_SCRIPT).take_ids(imported, imported.atlas)
		Lazy.l(ATLAS_SCRIPT).sync_far(imported)
	return save(imported, defs, game_version)


## An import that didn't finish, undone: what it wrote goes, and the world it was replacing comes back.
## Safe to be cut short and run again (the marker goes before the first file comes back).
func _undo_import() -> void:
	_remove_tree(dir.path_join(IMPORT_NEW))
	var old := dir.path_join(IMPORT_OLD)
	if not DirAccess.dir_exists_absolute(old):
		return
	if FileAccess.file_exists(old.path_join(IMPORT_MOVED)):
		for p in _world_files():
			DirAccess.remove_absolute(p)
		_remove_tree(dir.path_join(MAPS))
		if DirAccess.remove_absolute(old.path_join(IMPORT_MOVED)) != OK:
			return
	for f in DirAccess.get_files_at(old):
		DirAccess.rename_absolute(old.path_join(f), dir.path_join(f))
	if DirAccess.dir_exists_absolute(old.path_join(MAPS)):
		DirAccess.rename_absolute(old.path_join(MAPS), dir.path_join(MAPS))
	DirAccess.remove_absolute(old)   # (empty now; anything that wouldn't move keeps it, for the next start)


static func _remove_tree(path: String) -> void:
	if not DirAccess.dir_exists_absolute(path):
		return
	for f in DirAccess.get_files_at(path):
		DirAccess.remove_absolute(path.path_join(f))
	for d in DirAccess.get_directories_at(path):
		_remove_tree(path.path_join(d))
	DirAccess.remove_absolute(path)


# For the checks only: the step of an import that fails (-1: none), and whether the app dies there.
var fault_at := -1
var fault_kills := false

func _fault() -> Error:
	if fault_at < 0:
		return OK
	fault_at -= 1
	return ERR_FILE_CANT_WRITE if fault_at < 0 else OK


## Debug builds only: moves the world files aside (never deletes them) so a new world
## can be founded. Returns the folder they went to, or "".
func wipe() -> String:
	flush()
	var to := dir.path_join("wiped").path_join(Time.get_datetime_string_from_system(true).replace(":", ""))
	DirAccess.make_dir_recursive_absolute(to)
	for n in [MAIN, TMP, PREV]:
		if FileAccess.file_exists(dir.path_join(n)):
			if DirAccess.rename_absolute(dir.path_join(n), to.path_join(n)) != OK:
				return ""
	for p in triple(dir.path_join(ATLAS)):   # 0.79: the cylinder and its frozen maps go with it
		if DirAccess.rename_absolute(p, to.path_join(p.get_file())) != OK:
			return ""
	if DirAccess.dir_exists_absolute(dir.path_join(MAPS)):
		if DirAccess.rename_absolute(dir.path_join(MAPS), to.path_join(MAPS)) != OK:
			return ""
	_seq = 0
	_atlas_text = ""
	return to


static func write_text(path: String, text: String) -> Error:
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f == null:
		return FileAccess.get_open_error()
	f.store_string(text)
	f.flush()
	var err := f.get_error()
	f.close()
	return err



# --- 0.79: the atlas and the frozen maps ------------------------------------------------------------

## The atlas document to write for the live map `w` ({} for a world of one map).
static func atlas_doc(w) -> Dictionary:
	if w == null or w.atlas.is_empty():
		return {}
	var a: Dictionary = w.atlas
	a["live"] = String(w.cell)   # (its `next_id` is handed on at a crossing, Atlas.hand_on_ids: the live map's own is in world.json, so ids handed out while playing don't rewrite the atlas)
	var d := {"format": ATLAS_FORMAT, "save_seq": 0, "saved_at_utc": Codec.utc_now()}
	for k in a:
		d[k] = a[k].duplicate(true) if (a[k] is Dictionary or a[k] is Array) else a[k]
	return d


## The atlas as a World keeps it, from its document (or an export's `atlas`).
static func atlas_from(d: Dictionary) -> Dictionary:
	var a: Dictionary = Entity._whole(d.duplicate(true))
	for k in ["format", "save_seq", "saved_at_utc"]:
		a.erase(k)
	if a.has("arrivals"):   # 1.6 (cowhide_gone): someone on their way between lands with a cowhide has three hides
		Lazy.l("res://sim/systems/cattle.gd").retire_cowhide(a.arrivals)
		Lazy.l("res://sim/systems/dyes.gd").retire_cloth({"arrivals": a.arrivals})   # (1.6, dye_the_garment: and dyed cloth)
	return a


## Writes the atlas when it differs from what was last written (thread-safe enough: the worker
## and the main thread never write it at once, `flush` sees to that). OK if there is none.
func _write_atlas(d: Dictionary) -> Error:
	if d.is_empty():
		return OK
	var body := d.duplicate(false)
	body.erase("saved_at_utc")
	var same := Codec.to_json(body)
	if same == _atlas_text:
		return OK
	_atlas_seq += 1
	d["save_seq"] = _atlas_seq
	var err := commit_to(dir.path_join(ATLAS), Codec.to_json(d))
	if err == OK:
		_atlas_text = same
	return err


## The newest complete atlas in its triple, or {}.
func read_atlas() -> Dictionary:
	var best := {}
	for p in triple(dir.path_join(ATLAS)):
		var d = JSON.parse_string(FileAccess.get_file_as_string(p))
		if d is Dictionary and d.get("format") == ATLAS_FORMAT and d.get("maps") is Dictionary:
			if best.is_empty() or int(d.get("save_seq", 0)) > int(best.get("save_seq", 0)):
				best = d
	return best


## The loaded live map given its cylinder: the atlas file's, else (a world from before 0.79, or a
## file's that lacks one) made for it by Atlas.ensure; then made consistent with world.json.
## A world of one map (no `cell`) is left as it is.
func _attach_atlas(w, defs, problems: Array) -> void:
	if w.cell == "":
		return
	var Atlas = Lazy.l(ATLAS_SCRIPT)
	var d := read_atlas()
	if not d.is_empty():
		_atlas_seq = int(d.get("save_seq", 0))
		w.atlas = atlas_from(d)
	elif w.atlas.is_empty():
		Atlas.ensure(w, defs)
	_reconcile(w, problems)
	Atlas.restyle(w, defs)   # 0.84 (folk): the unbuilt lands' unknown villages named in their kinds' styles, once
	Atlas.take_ids(w, w.atlas)
	Atlas.ring_old(w, defs)   # 0.94: the live land's guard villages rung, once
	var lifted: int = Lazy.l("res://sim/systems/age_skills.gd").lift(w, defs)   # 1.3 (skill_pace_retrofit): an older world's villagers' skills raised to their years, once
	if lifted > 0:
		print("age_skills: %d villagers' skills raised to their years" % lifted)
	Atlas.sync_far(w)


## world.json is the commit point: the atlas agrees with it.
func _reconcile(w, problems: Array) -> void:
	var Atlas = Lazy.l(ATLAS_SCRIPT)
	var a: Dictionary = w.atlas
	if String(a.get("live", "")) != w.cell:
		problems.append("the atlas had %s live; the world file is %s (a crossing that didn't finish: it is undone)" % [a.get("live", ""), w.cell])
		a["live"] = w.cell
	for k in a.get("maps", {}):   # built is: live, or a frozen file of its own (the files win over the atlas's word)
		var m: Dictionary = a.maps[k]
		var built: bool = String(k) == w.cell or has_map(String(k))
		if built != (String(m.get("state", "")) == "built"):
			m["state"] = "built" if built else "summary"
	if not a.maps.has(w.cell):
		return
	a.maps[w.cell]["state"] = "built"
	# a band sent home that world.json still holds was never sent
	var arr: Dictionary = a.get("arrivals", {})
	for hk in arr.keys():
		var keep := []
		for d in arr[hk]:
			var e = w.entities.get(int(d.get("id", -1)))
			if e != null and e.alive and not Atlas.is_stub(e):
				continue
			keep.append(d)
		if keep.is_empty():
			arr.erase(hk)
		else:
			arr[hk] = keep


const ATLAS_SCRIPT := "res://sim/systems/atlas.gd"
const Lazy := preload("res://sim/core/lazy.gd")
const Entity := preload("res://sim/state/entity.gd")


static func map_file(k: String) -> String:
	# (1.1, import_paths: a key is "c,r" by Atlas.key; anything else is kept to one plain file name, never a path)
	return k.replace(",", "_").replace("/", "_").replace("\\", "_").replace("..", "_") + ".json"


func map_path(k: String) -> String:
	DirAccess.make_dir_recursive_absolute(dir.path_join(MAPS))
	return dir.path_join(MAPS).path_join(map_file(k))


## Whether map `k` has a frozen file.
func has_map(k: String) -> bool:
	return not triple(dir.path_join(MAPS).path_join(map_file(k))).is_empty()


## Writes the map left (frozen at its clock): its own triple under maps/. Once, when it is left.
## Safe off the main thread (it touches no state of this Store). OK, or the error.
func freeze_map(w, defs, game_version: String) -> Error:
	w.frozen_at = w.time
	w.save_seq += 1
	var text := Codec.to_json(Codec.to_dict(w, defs, game_version))
	var err := commit_to(map_path(w.cell), text)
	if err != OK:
		w.save_seq -= 1
	return err


## The frozen map `k`, newest complete file of its triple: {world, error, problems}.
func load_map(k: String, defs) -> Dictionary:
	var best := {}
	var notes := []
	for p in triple(dir.path_join(MAPS).path_join(map_file(k))):
		var r := read_world_file(p, defs)
		if r.world == null:
			notes.append("%s: %s" % [p.get_file(), r.error])
		elif best.is_empty() or r.world.save_seq > best.world.save_seq:
			best = r
	if best.is_empty():
		return {"world": null, "error": "; ".join(notes) if not notes.is_empty() else "no file", "problems": []}
	best.problems.append_array(notes)
	return best


## Every frozen map's document as it is on disk (for an export): key -> document.
func frozen_docs(w) -> Dictionary:
	var out := {}
	if w == null or w.atlas.is_empty():
		return out
	for k in w.atlas.get("maps", {}):
		if String(k) == w.cell or not has_map(String(k)):
			continue
		var best = null
		for p in triple(dir.path_join(MAPS).path_join(map_file(String(k)))):
			var d = JSON.parse_string(FileAccess.get_file_as_string(p))
			if d is Dictionary and d.get("format") == Codec.FORMAT and (best == null or int(d.get("save_seq", 0)) > int(best.get("save_seq", 0))):
				best = d
		if best != null:
			out[String(k)] = best
	return out
