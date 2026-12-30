extends RefCounted
## 1.5 (travel_time_shown): how long it is from village to village, in words and chips
## (sim/systems/ways.gd measures it).

const Ways := preload("res://sim/systems/ways.gd")
const Lazy := preload("res://sim/core/lazy.gd")
const Pictures := preload("res://view/pictures.gd")

const NUMBERS := ["", "an", "two", "three", "four", "five", "six", "seven", "eight", "nine", "ten", "eleven", "twelve"]
const BARS := {"ford": "a ford", "water": "water", "woods": "woods", "rock": "rock", "wall": "a wall"}


## A walk of `tiles` (of open ground) in words, to the half hour: "two and a half hours".
static func hours(defs, tiles: float) -> String:
	return words(Ways.hours(defs, tiles))


static func words(h: float) -> String:
	var halves := maxi(1, roundi(h * 2.0))
	var whole := halves / 2
	var half := halves % 2 == 1
	if whole == 0:
		return "half an hour"
	if whole >= NUMBERS.size():
		return "%d hours" % whole
	if whole == 1:
		return "an hour and a half" if half else "an hour"
	return "%s%s hours" % [NUMBERS[whole], " and a half" if half else ""]


static func _short(h: float) -> String:
	var halves := maxi(1, roundi(h * 2.0))
	return ("%d h" % (halves / 2)) if halves % 2 == 0 else "%.1f h" % (halves / 2.0)


static func _cart_icon(defs) -> Texture2D:
	return Pictures.of(defs, "structure:oxcart" if defs.has("structures", "oxcart") else "item:handcart")


## {chips, said}: on foot, and by cart (or what stops one), from `home` to `to`; {} until measured.
static func chips(world, defs, home: String, to: String) -> Dictionary:
	if home == to or not world.place_ids.has(home) or not world.place_ids.has(to):
		return {}
	var w: Array = Ways.way(world, home, to)
	if w.is_empty():
		return {}
	# 1.5 (way_from_home; the designer: "is that the distance from my home village or my current location?... e.g.
	# '5h from Ardbakk'"): village to village, so it says which it starts from, before the figures and in the words
	var start: String = Lazy.l("res://view/news_text.gd").place(world, home)
	if int(w[0]) < 0:
		return {"chips": [{"text": "From " + start}, {"icon": Pictures.stat("pace"), "text": "No way", "tone": "bad"}], "said": "There's no way there on foot."}
	var foot: float = Ways.hours(defs, int(w[0]) / 10.0)
	var out := [{"text": "From " + start}, {"icon": Pictures.stat("pace"), "text": _short(foot), "tone": ""}]
	var said := "%s on foot from %s." % [words(foot), start]
	said = said.substr(0, 1).to_upper() + said.substr(1)
	if int(w[1]) >= 0:
		var by: float = Ways.hours(defs, int(w[1]) / 10.0)
		out.append({"icon": _cart_icon(defs), "text": _short(by), "tone": ""})
		said += "\n%s by oxcart." % (words(by).substr(0, 1).to_upper() + words(by).substr(1))
	elif BARS.has(String(w[3])):
		var bar := String(BARS[String(w[3])])
		out.append({"icon": _cart_icon(defs), "text": bar.trim_prefix("a ").capitalize(), "tone": "bad"})
		said += "\nAn oxcart can't get there: %s in the way, %s." % [bar + (" are" if bar == "woods" else " is"),
				Lazy.l("res://view/news_text.gd").bearing(world, world.pc_entity(), Vector2i(int(w[4]), int(w[5])))]
		if String(w[3]) in ["ford", "water"]:
			said += " A bridge would let it through."
	return {"chips": out, "said": said}
