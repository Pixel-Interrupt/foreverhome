extends RefCounted
## 0.93 (designer: "Oxford commas are mandatory"): the one way a list is said. Two things take
## "a and b"; three or more take the serial comma, "a, b, and c". Everything that builds a list
## of words for the screen (sim or view) goes through here; never `", ".join(...) + " and " + last`.

## "a", "a and b", "a, b, and c". `conj` for "or".
static func and_list(items, conj := "and") -> String:
	var a: Array = []
	for x in items:
		a.append(String(x))
	match a.size():
		0:
			return ""
		1:
			return a[0]
		2:
			return "%s %s %s" % [a[0], conj, a[1]]
	return ", ".join(a.slice(0, a.size() - 1)) + ", " + conj + " " + a[-1]


static func or_list(items) -> String:
	return and_list(items, "or")
