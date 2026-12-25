extends Control
## The year at a glance (0.28, playtest: "tap autumn day 13 to see how long each month and
## season is with a visualisation of temperatures and harvest/sowing times"). Four seasons
## side by side, each as long as it is; how cold and warm each runs, with the frost line;
## how long the daylight lasts; and under them a bar for every thing that has a season:
## each crop's sowing and the harvest that follows, and what can be gathered when. A line
## marks today. Everything is read from the data.

const Palette := preload("res://view/palette.gd")
const UI := preload("res://view/ui_theme.gd")
const Clock := preload("res://sim/core/clock.gd")

const SEASON_COLOURS := {"spring": Color("9cc46a"), "summer": Color("e3c452"), "autumn": Color("d08a3e"), "winter": Color("9fb7cc")}
const HEAD := 26.0
const TEMP := 78.0
const LIGHT := 30.0
const ROW := 21.0
const LABEL_W := 92.0

var defs
var time := 0
var rows: Array = []    # [{label, spans: [[from_day, to_day, colour, hollow]]}] in days of the year


var temps := {}         # 1.0 (climate_rows): season -> [coldest, warmest] of the live land's band (Climate.temperature); {} the climate's own


func setup(p_defs, p_time: int, p_temps := {}) -> void:
	temps = p_temps
	# 0.86 (playtest: the year card wouldn't scroll by touch): a drag that starts on the card goes on
	# to the sheet's list (Sheet's scroll_deadzone), as the rows' buttons do; the card takes no taps
	mouse_filter = Control.MOUSE_FILTER_PASS
	defs = p_defs
	time = p_time
	rows = _rows()
	custom_minimum_size = Vector2(0, HEAD + TEMP + LIGHT + 14.0 + ROW * rows.size() + 8.0)
	queue_redraw()


func _seasons() -> Array:
	return defs.config.calendar.seasons


func _days() -> int:
	return int(defs.config.calendar.season_days)


## The spans of days in which each of `seasons` runs: [[from, to]], neighbours joined.
func _spans(seasons: Array) -> Array:
	var out := []
	var all := _seasons()
	for i in all.size():
		if all[i] in seasons:
			if not out.is_empty() and int(out[-1][1]) == i * _days():
				out[-1][1] = (i + 1) * _days()
			else:
				out.append([i * _days(), (i + 1) * _days()])
	return out


func _rows() -> Array:
	var out := []
	var year := _days() * _seasons().size()
	for cid in defs.listed("crops"):
		var c: Dictionary = defs.get_def("crops", cid)
		var sow: Array = []
		for pid in defs.listed("processes"):
			var p: Dictionary = defs.get_def("processes", pid)
			if String(p.get("plants", "")) == cid:
				sow = p.get("requires", {}).get("season", [])
		var spans := []
		for sp in _spans(sow):
			spans.append([sp[0], sp[1], Color("6a9a3a"), false])                                              # sow
			spans.append([int(sp[0]) + int(c.grow_days), mini(year, int(sp[1]) + int(c.grow_days)), Color("c9962a"), true])   # harvest
		out.append({"label": "%s" % String(c.label), "spans": spans})
	for pid in defs.listed("processes"):
		var p: Dictionary = defs.get_def("processes", pid)
		var req: Dictionary = p.get("requires", {})
		if String(p.get("kind", "")) != "gather" or not req.has("season"):
			continue
		var spans := []
		for sp in _spans(req.season):
			spans.append([sp[0], sp[1], Color("7f9a8a"), false])
		out.append({"label": String(p.label), "spans": spans})
	for aid in defs.listed("animals"):
		var a: Dictionary = defs.get_def("animals", aid)
		if a.has("livestock") and a.livestock.has("grazes"):
			var spans := []
			for sp in _spans(a.livestock.grazes):
				spans.append([sp[0], sp[1], Color("a9b86a"), false])
			out.append({"label": "%s grazes" % String(a.label), "spans": spans})
		if bool(a.get("hostile", false)) and a.has("spawn"):
			var spans := []
			for sp in _spans(a.spawn.get("seasons", [])):
				spans.append([sp[0], sp[1], Color("b0504a"), false])
			out.append({"label": "%s about" % String(a.label), "spans": spans})
	return out


func _draw() -> void:
	if defs == null:
		return
	var seasons := _seasons()
	var days := _days()
	var year := days * seasons.size()
	var x0 := LABEL_W
	var w: float = size.x - LABEL_W - 4.0
	var per: float = w / float(year)
	var f := UI.font(600)
	var small := UI.px(11)
	var temps: Dictionary = self.temps if not self.temps.is_empty() else defs.config.climate.temperature
	var lo := 1e9
	var hi := -1e9
	for s in seasons:
		lo = minf(lo, float(temps[s][0]))
		hi = maxf(hi, float(temps[s][1]))
	lo = floorf(lo / 5.0) * 5.0
	hi = ceilf(hi / 5.0) * 5.0
	var ty := HEAD
	var temp_y := func(t: float) -> float: return ty + 6.0 + (TEMP - 12.0) * (1.0 - (t - lo) / maxf(1.0, hi - lo))
	for i in seasons.size():
		var s: String = seasons[i]
		var col: Color = SEASON_COLOURS.get(s, Palette.PANEL_HI)
		var sx: float = x0 + i * days * per
		var sw: float = days * per
		draw_rect(Rect2(sx, 0, sw - 1.0, HEAD - 2.0), col)
		draw_string(f, Vector2(sx + 4.0, 17.0), s.capitalize(), HORIZONTAL_ALIGNMENT_LEFT, sw - 6.0, UI.px(12), Palette.TEXT)
		draw_rect(Rect2(sx, ty, sw - 1.0, TEMP), Color(col, 0.22))
		# How cold and how warm: a bar from the season's coldest day to its warmest.
		var a: float = temp_y.call(float(temps[s][1]))
		var b: float = temp_y.call(float(temps[s][0]))
		draw_rect(Rect2(sx + sw * 0.3, a, sw * 0.4, b - a), Color("c2542a") if float(temps[s][0]) >= 0.0 else Color("5f8fb4"))
		draw_string(f, Vector2(sx + sw * 0.3 - 2.0, a - 2.0), "%d°" % int(temps[s][1]), HORIZONTAL_ALIGNMENT_LEFT, -1, small, Palette.TEXT)
		draw_string(f, Vector2(sx + sw * 0.3 - 2.0, b + 11.0), "%d°" % int(temps[s][0]), HORIZONTAL_ALIGNMENT_LEFT, -1, small, Palette.TEXT)
		# Daylight: the lit part of the day.
		var light: Array = defs.config.calendar.daylight[s]
		var ly := HEAD + TEMP + 2.0
		draw_rect(Rect2(sx, ly, sw - 1.0, LIGHT - 6.0), Color("3a4a66"))
		draw_rect(Rect2(sx + sw * float(light[0]) / 24.0, ly, sw * float(int(light[1]) - int(light[0])) / 24.0 - 1.0, LIGHT - 6.0), Color("f0d877"))
		draw_string(f, Vector2(sx + 3.0, ly + 16.0), "%dh light" % (int(light[1]) - int(light[0])), HORIZONTAL_ALIGNMENT_LEFT, sw - 4.0, small, Palette.TEXT)
	# The frost line.
	if lo < 0.0:
		var fy: float = temp_y.call(0.0)
		draw_line(Vector2(x0, fy), Vector2(x0 + w, fy), Color("5f8fb4"), 1.0)
		draw_string(f, Vector2(2.0, fy + 4.0), "frost below", HORIZONTAL_ALIGNMENT_LEFT, LABEL_W - 4.0, small, Color("3f6f94"))
	draw_string(f, Vector2(2.0, HEAD + 14.0), "Cold and warm", HORIZONTAL_ALIGNMENT_LEFT, LABEL_W - 4.0, small, Palette.MUTED)
	draw_string(f, Vector2(2.0, HEAD + TEMP + 18.0), "Daylight", HORIZONTAL_ALIGNMENT_LEFT, LABEL_W - 4.0, small, Palette.MUTED)
	# What has a season.
	var ry := HEAD + TEMP + LIGHT + 10.0
	for i in rows.size():
		var r: Dictionary = rows[i]
		var y: float = ry + i * ROW
		if i % 2 == 0:
			draw_rect(Rect2(0, y, size.x, ROW), Color(Palette.PANEL_HI, 0.45))
		draw_string(f, Vector2(2.0, y + 15.0), String(r.label), HORIZONTAL_ALIGNMENT_LEFT, LABEL_W - 4.0, small, Palette.TEXT)
		for sp in r.spans:
			var rect := Rect2(x0 + float(sp[0]) * per, y + 4.0, maxf(2.0, (float(sp[1]) - float(sp[0])) * per - 1.0), ROW - 8.0)
			if bool(sp[3]):
				draw_rect(rect, Color(sp[2], 0.35))
				draw_rect(rect, sp[2], false, 2.0)
			else:
				draw_rect(rect, sp[2])
	# Today.
	var today: float = float(Clock.day(time) % year) + float(time % Clock.DAY) / float(Clock.DAY)
	var tx: float = x0 + today * per
	draw_line(Vector2(tx, 0), Vector2(tx, size.y), Palette.PROGRESS, 2.0)   # 0.91: where the year is now, blue (not red: nothing is wrong)
	draw_string(UI.font(700), Vector2(clampf(tx + 3.0, x0, size.x - 40.0), HEAD + TEMP - 2.0), "today", HORIZONTAL_ALIGNMENT_LEFT, -1, small, Palette.PROGRESS)
