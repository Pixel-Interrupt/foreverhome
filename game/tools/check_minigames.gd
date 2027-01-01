extends SceneTree
## The lesson minigames (0.26, view/minigames.gd): every game can be played through, a
## perfect round scores high and a bad one low, and every skill has one (1.1, social_minigame:
## Social too, `talk`, played at every tier here). tests/test_minigames.py runs it.
##   godot --headless --path game --script res://tools/check_minigames.gd

const Minigames := preload("res://view/minigames.gd")
const Defs := preload("res://sim/defs/defs.gd")

var _score := -1.0


func _initialize() -> void:
	var defs := Defs.new()
	if not defs.load_dir("res://data"):
		print("data errors:\n" + "\n".join(defs.errors))
		quit(1)
		return
	var failed := 0
	for sk in defs.listed("skills"):
		if not load("res://sim/systems/skill_split.gd").taught_by_people(sk):
			continue   # (1.6: nobody gives a lesson in what everyone knows, so there's none to practise)
		if not Minigames.has_game(sk):
			print("FAIL %s: no game to practise it with" % sk)
			failed += 1
			continue
		for well in [true, false]:
			var msg := _play(sk, well)
			print(("PASS " if msg == "" else "FAIL ") + "%s played %s" % [sk, "well" if well else "badly"] + ("" if msg == "" else ": " + msg))
			if msg != "":
				failed += 1
	var msg := _arrows_stick()
	print(("PASS " if msg == "" else "FAIL ") + "ranged with two targets: hits stay stuck in them" + ("" if msg == "" else ": " + msg))
	if msg != "":
		failed += 1
	for name in ["social_has_a_game_of_its_own", "social_talk_timing", "social_talk_faces", "the_wall_scores_its_height"]:
		msg = call(name)
		print(("PASS " if msg == "" else "FAIL ") + name + ("" if msg == "" else ": " + msg))
		if msg != "":
			failed += 1
	print("ALL PASS" if failed == 0 else "FAILED %d" % failed)
	quit(0 if failed == 0 else 1)


## Plays a skill's game through by the board's own moves: perfectly, or as badly as can be.
func _play(skill: String, well: bool, tier := 0) -> String:
	var b := Minigames.Board.new()
	root.add_child(b)
	b.size = Vector2(360, 420)
	_score = -1.0
	b.finished.connect(func(s): _score = s)
	var opts: Dictionary = Minigames.GAMES[skill]
	b.start(String(opts.game), opts, tier)
	var guard := 0
	while b.playing and guard < 5000:
		guard += 1
		match b.game:
			"sigil":
				if well:
					b._reached = b._sign.size()
					b._sign_over(true)
				else:
					b._left = 0.0
					b.step(0.01)
			"stack":
				var top: Array = b._widths[-1]
				b._beam_x = float(top[0]) if well else (float(top[0]) + float(top[1]) + 0.05)
				b._beam_x = minf(b._beam_x, 2.0)
				b._set_down()
			"strike":
				if b._pause > 0.0:
					b.step(0.5)
				else:
					b._mark = b._zone if well else fposmod(b._zone + 0.5, 1.0)
					b._strike()
			"beat", "grow":   # (0.99: the oak's game is the beat's timing up a trunk)
				if well:
					for mk in b._marks:
						b._mark = float(mk)
						b._beat()
				b._mark = 1.0
				b.step(0.001)
			"pick":
				for c in b._cells:
					c[1] = bool(c[0]) == well
				b._left = 0.0
				b.step(0.001)
			"pairs":
				if well:
					for k in 4:
						var idx := []
						for i in b._cards.size():
							if int(b._cards[i][0]) == k:
								idx.append(i)
						b._turn(idx[0])
						b._turn(idx[1])
				else:
					b._left = 0.0
					b.step(0.001)
			"follow":
				b._showing = false
				if well:
					b._step(int(b._trail[b._stepped]))
				else:
					var wrong := 0
					while wrong in b._trail:
						wrong += 1
					b._step(wrong if wrong < 16 else (int(b._trail[0]) + 1) % 16)
			"guard":
				if b._pause > 0.0:
					b.step(0.5)
				else:
					b._guard(b._side if well else (b._side + 2) % 4)
			"talk":   # (1.1) well: wait them out, then answer at once with the reply that fits; badly: talk over them
				if b._pause > 0.0:
					b.step(0.5)
				elif well and not b._your_turn:
					b.step(0.02)
				else:
					b._reply(b.fitting_reply() if tier >= 2 else -1)
	b.queue_free()
	if b.playing:
		return "the round never ended"
	if _score < 0.0 or _score > 1.0:
		return "the score should be 0..1, was %s" % _score
	if well and _score < 0.85:
		return "a perfect round should score high, scored %.2f" % _score
	if not well and _score > 0.25:
		return "a hopeless round should score low, scored %.2f" % _score
	return ""


## 1.1 (wall_height_score; the designer: "Raise the wall should reward how high you get not total
## volume, if the player manages to stack some thin ones that should be rewarded"): a wall of thin beams
## laid all the way up scores full marks; a wide wall that stops at three courses scores three of seven.
func the_wall_scores_its_height() -> String:
	var b := Minigames.Board.new()
	root.add_child(b)
	b.size = Vector2(360, 420)
	_score = -1.0
	b.finished.connect(func(s): _score = s)
	var opts: Dictionary = Minigames.GAMES["construction"]
	b.start(String(opts.game), opts, 0)
	var first := true
	var guard := 0
	while b.playing and guard < 100:
		guard += 1
		var top: Array = b._widths[-1]
		b._beam_x = (float(top[0]) + float(top[1]) - 0.04) if first else float(top[0])   # the first a sliver over the edge, then square on it
		first = false
		b._set_down()
	b.queue_free()
	if absf(_score - 1.0) > 0.001:
		return "a thin wall laid to the top scored %.2f, wanted 1" % _score
	b = Minigames.Board.new()
	root.add_child(b)
	b.size = Vector2(360, 420)
	_score = -1.0
	b.finished.connect(func(s): _score = s)
	b.start(String(opts.game), opts, 0)
	for k in 3:
		b._beam_x = float(b._widths[-1][0])
		b._set_down()
	b._beam_x = 2.0   # the fourth misses the wall
	b._set_down()
	b.queue_free()
	if absf(_score - 3.0 / float(Minigames.Board.COURSES)) > 0.001:
		return "a wide wall of three courses scored %.2f, wanted %.2f" % [_score, 3.0 / float(Minigames.Board.COURSES)]
	return ""


## 1.1 (arrows_stick): the ranged game with two targets (tier 2): every arrow that hits stays in the
## target it hit for the rest of the round, drawn there as the target drifts and is set up anew each
## blow; a miss doesn't stick.
func _arrows_stick() -> String:
	var b := Minigames.Board.new()
	root.add_child(b)
	b.size = Vector2(360, 420)
	var opts: Dictionary = Minigames.GAMES["ranged"]
	b.start(String(opts.game), opts, 2)
	var out := ""
	var hits := 0
	var blows := 0
	if not b.has_method("stuck_points"):
		b.queue_free()
		return "the board keeps no stuck arrows"
	while b.playing and blows < 3 and out == "":
		if b._zone2 < 0.0:
			out = "no second target at tier 2"
			break
		# the first target hit, the second missed wide (never the white one), then the second hit
		b._mark = b._zone
		b._strike()
		hits += 1
		if b.stuck_points().size() != hits:
			out = "after a hit, %d arrows stuck (want %d)" % [b.stuck_points().size(), hits]
			break
		b._mark = b._zone2
		b._strike()
		hits += 1
		var pts: Array = b.stuck_points()
		if pts.size() != hits:
			out = "after the second hit, %d arrows stuck (want %d)" % [pts.size(), hits]
			break
		b.step(0.5)   # (the beat after the blow, then the next blow's targets, set up anew)
		blows += 1
		if b.playing:
			b.step(0.4)   # both targets drift
		for p in b.stuck_points():
			var c: Vector2 = p[0]
			if (p[1] as Vector2).distance_to(c) > float(p[2]):
				out = "an arrow drawn outside its target after it drifted: %s from %s, radius %.1f" % [p[1], c, p[2]]
				break
	if out == "" and b.stuck_points().size() != hits:
		out = "%d stuck at the end of three blows (want %d): not kept for the round" % [b.stuck_points().size(), hits]
	if out == "" and b.playing:
		var before: int = b.stuck_points().size()
		var far := 0.0   # (the spot on the bar furthest from every target, the white one too)
		var best := -1.0
		for k in 101:
			var x := float(k) / 100.0
			var d := 1.0
			for z in [b._zone, b._zone2, b._decoy]:
				if float(z) >= 0.0:
					d = minf(d, absf(x - float(z)))
			if d > best:
				best = d
				far = x
		b._mark = far
		b._strike()
		if b.stuck_points().size() != before:
			out = "a miss stuck in a target"
	b.queue_free()
	return out


# --- 1.1 social_minigame ---------------------------------------------------------------------------

## Social has a practice game, its own mechanic (`talk`), with its words and a sentence a tier, and it
## plays through well and badly at every tier (the loop above plays a beginner's).
func social_has_a_game_of_its_own() -> String:
	if not Minigames.has_game("social"):
		return "Social has no practice game"
	var g: Dictionary = Minigames.GAMES["social"]
	if String(g.game) != "talk" or String(g.get("name", "")) == "" or String(g.get("hint", "")) == "" or g.get("more", []).size() != 3:
		return "Social's game should be `talk`, with a name, a hint, and a sentence for each tier above the first: %s" % [g]
	for t in [1, 2, 3]:
		for well in [true, false]:
			var msg := _play("social", well, t)
			if msg != "":
				return "tier %d played %s: %s" % [t, "well" if well else "badly", msg]
	return ""


## A beginner's round by its rules: an answer while they talk cuts in (nothing for the line); a
## breath (tier 1+) is still their turn; an answer soon after they stop is full marks, a late one
## less; none at all lets it go quiet (nothing).
func social_talk_timing() -> String:
	var b := _talk_board(1)
	# cut in on the first line
	b.step(0.2)
	if b._your_turn:
		return "they should still be talking a fifth of a second in"
	b._reply(-1)
	if b._scores.size() != 1 or float(b._scores[0]) != 0.0 or b._answer != -1:
		return "talking over them should score nothing: %s" % [b._scores]
	b.step(1.0)
	# a line with a breath in it: an answer during the breath cuts in too
	var guard := 0
	while b.playing and float(b._lines[b._line][1]) < 0.0 and guard < 20:
		guard += 1
		_wait_turn(b)
		b._reply(-1)
		b.step(1.0)
	if not b.playing:
		return "no line with a breath at tier 1"
	while b._breathing <= 0.0 and not b._your_turn:
		b.step(0.02)
	if b._your_turn:
		return "the breath never came"
	var n: int = b._scores.size()
	b._reply(-1)
	if b._scores.size() != n + 1 or float(b._scores[-1]) != 0.0:
		return "an answer in their breath should cut in: %s" % [b._scores]
	b.step(1.0)
	# soon: full marks; late: less, but something
	_wait_turn(b)
	b._reply(-1)
	if float(b._scores[-1]) < 0.999:
		return "an answer as soon as they stop should be full marks: %.3f" % float(b._scores[-1])
	b.step(1.0)
	_wait_turn(b)
	b.step(b._gap_len - 0.05)
	b._reply(-1)
	var late := float(b._scores[-1])
	if late <= 0.0 or late >= 0.9:
		return "an answer at the last moment should count for less, but something: %.3f" % late
	b.step(1.0)
	# none: it goes quiet
	_wait_turn(b)
	n = b._scores.size()
	b.step(b._gap_len + 0.05)
	if b._scores.size() != n + 1 or float(b._scores[-1]) != 0.0 or b._answer != -3:
		return "no answer at all should score nothing: %s" % [b._scores]
	b.queue_free()
	return ""


## From tier 2 the reply must fit the face: on time but the wrong one counts for little; and the
## round counts so many breaths a tier (0, 2, 3, or 4 of the six lines).
func social_talk_faces() -> String:
	for t in 4:
		var b := _talk_board(t)
		var breaths := 0
		for l in b._lines:
			breaths += 1 if float(l[1]) >= 0.0 else 0
		b.queue_free()
		if breaths != int(Minigames.Board.TALK_BREATHS[t]):
			return "tier %d: %d lines with a breath (want %d)" % [t, breaths, int(Minigames.Board.TALK_BREATHS[t])]
	var b := _talk_board(2)
	_wait_turn(b)
	b._reply((b.fitting_reply() + 1) % 3)
	if absf(float(b._scores[-1]) - Minigames.Board.TALK_WRONG) > 0.001:
		return "the wrong reply on time should count for little: %.3f" % float(b._scores[-1])
	b.step(1.0)
	_wait_turn(b)
	b._reply(b.fitting_reply())
	if float(b._scores[-1]) < 0.999:
		return "the reply that fits, on time, should be full marks: %.3f" % float(b._scores[-1])
	b.queue_free()
	return ""


func _talk_board(t: int) -> Minigames.Board:
	var b := Minigames.Board.new()
	root.add_child(b)
	b.size = Vector2(360, 420)
	b.rng.seed = 110 + t
	b.start("talk", Minigames.GAMES["social"], t)
	return b


func _wait_turn(b) -> void:
	var guard := 0
	while b.playing and not b._your_turn and guard < 1000:
		guard += 1
		b.step(0.02)
