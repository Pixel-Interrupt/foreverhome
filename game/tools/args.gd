extends RefCounted
## Reads "-- --key value --flag" arguments for the headless tools.

static func parse() -> Dictionary:
	var out := {}
	var a := OS.get_cmdline_user_args()
	var i := 0
	while i < a.size():
		if a[i].begins_with("--"):
			var key := a[i].substr(2)
			if i + 1 < a.size() and not a[i + 1].begins_with("--"):
				out[key] = a[i + 1]
				i += 1
			else:
				out[key] = "true"
		i += 1
	return out
