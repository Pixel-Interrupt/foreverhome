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


## 1.3 (and_more_oxford; a newcomer's playtest: "Water, Berries and 10 more"): the first of a list and
## how many more, the "N more" as the list's last item, serial comma and all: "a, b, c, and 10 more",
## "a and 2 more"; with nothing more, the list itself.
static func and_more(shown, more: int, conj := "and") -> String:
	var a: Array = []
	for x in shown:
		a.append(String(x))
	if more > 0:
		a.append("%d more" % more)
	return and_list(a, conj)


## 1.3: a count in words, capitalised for the start of a line ("Ten"), to twenty; past that, the figure.
const COUNTS := ["No", "One", "Two", "Three", "Four", "Five", "Six", "Seven", "Eight", "Nine", "Ten", "Eleven", "Twelve",
		"Thirteen", "Fourteen", "Fifteen", "Sixteen", "Seventeen", "Eighteen", "Nineteen", "Twenty"]

static func count_word(n: int) -> String:
	return COUNTS[n] if n >= 0 and n < COUNTS.size() else str(n)
