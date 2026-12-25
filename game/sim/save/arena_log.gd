extends RefCounted
## 0.67.1 (playtest: "definitely log everything that happens in the arena, that's a gold mine for
## balance"): every Arena match is one line of JSON appended to `matches.jsonl` in its own folder
## (on the phone user://arena, files/arena/ of the app's data: `adb exec-out run-as
## app.foreverhome.game cat files/arena/matches.jsonl > matches.jsonl`), the record
## Arena.record makes. Past MOST bytes the file becomes `matches.prev.jsonl` (the one before is
## let go) and a new one is begun, so the two never hold more than about twice MOST. This is the
## only thing the Arena writes: the world's save is never touched (Store refuses an Arena's world).
## `scripts/arena_report.py` reads it.

const DIR := "user://arena"
const FILE := "matches.jsonl"
const PREV := "matches.prev.jsonl"
const MOST := 5 * 1024 * 1024


## Appends `record` as one line to `dir`'s matches.jsonl, rotating first if it has grown past
## `most`. Returns the file's path, or "" if it could not be written.
static func append(record: Dictionary, dir := DIR, most := MOST) -> String:
	DirAccess.make_dir_recursive_absolute(dir)
	var path := dir.path_join(FILE)
	if FileAccess.file_exists(path):
		var f := FileAccess.open(path, FileAccess.READ)
		var size := f.get_length() if f != null else 0
		f = null
		if size > most:
			var prev := dir.path_join(PREV)
			if FileAccess.file_exists(prev):
				DirAccess.remove_absolute(prev)
			DirAccess.rename_absolute(path, prev)
	var out := FileAccess.open(path, FileAccess.READ_WRITE) if FileAccess.file_exists(path) else FileAccess.open(path, FileAccess.WRITE)
	if out == null:
		return ""
	out.seek_end()
	out.store_line(JSON.stringify(record))
	out.close()
	return path


## The records in a matches file, oldest first (checks and tools).
static func read(path: String) -> Array:
	var out := []
	if not FileAccess.file_exists(path):
		return out
	for line in FileAccess.get_file_as_string(path).split("\n", false):
		var v = JSON.parse_string(line)
		if v is Dictionary:
			out.append(v)
	return out
