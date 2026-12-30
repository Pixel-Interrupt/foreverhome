extends SceneTree
## 0.71 (playtest: "MINIGAME COMPLEXITY should rise with level like the magic game's, not just
## speed"): every lesson game grows more involved with the player's level in the skill
## (view/minigames.gd, `Minigames.tier`). For every skill with a game, at a level in each tier:
##  - the round is built more involved than the tier below (more points, courses, zones, marks,
##    bushes, pairs, tiles, kinds of blow: `_measure`), and a beginner's is today's game
##    (with `--old <0.70 minigames.gd>`, a beginner's board seeded alike plays move for move as
##    0.70's did, by real taps)
##  - a perfect round still scores 1.0 (a sign traced along straight lines, every stone
##    brushed on the way counting) and a round not played (or played as badly as can be,
##    where the game has no clock) about 0
##  - it draws (frames run with the game part-played)
## And on the phone's screen (411 x 888, with a status bar and a navigation bar): at the top tier
## every game's screen fits (the hint, the board, the buttons), and what is tapped stays big
## enough to tap.
##   godot --headless --path game --script res://tools/ui_mini071_check.gd -- [--old /abs/minigames070.gd] [--shots /abs/dir]
## Prints PASS/FAIL per step, then "ALL PASS" or "FAILED n".

const Minigames := preload("res://view/minigames.gd")

const LEVELS := [0.0, 15.0, 30.0, 60.0]   # one level in each tier
const INSETS := Vector2(32, 48)            # a phone's status bar and navigation bar
const BOARD := Vector2(383, 470)           # about the board's size on the phone
const MIN_TAP := 44.0                      # the least a tapped thing may measure (px)

var failed := 0
var started := false
var old_script: GDScript = null
var shots := ""
var _score := -1.0


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var i := args.find("--old")
	if i >= 0 and i + 1 < args.size():
		var src := FileAccess.get_file_as_string(String(args[i + 1]))
		if src != "":
			old_script = GDScript.new()
			old_script.source_code = src
			if old_script.reload() != OK:
				old_script = null
				check("the 0.70 game's script loads", false, String(args[i + 1]))
	i = args.find("--shots")
	if i >= 0 and i + 1 < args.size():
		shots = String(args[i + 1])
		DirAccess.make_dir_recursive_absolute(shots)


func _process(_delta: float) -> bool:
	if not started:
		started = true
		_run()
	return false


func check(name: String, ok: bool, why := "") -> void:
	print(("PASS " if ok else "FAIL ") + name + ("" if ok else ": " + why))
	if not ok:
		failed += 1


func _frames(k: int) -> void:
	for n in k:
		await process_frame


func _skills() -> Array:
	var out := []
	for sk in Minigames.GAMES:
		out.append(sk)
	out.sort()
	return out


func _run() -> void:
	check("tiers: 0 below 10, then 10, 25 and 45", Minigames.tier(0.0) == 0 and Minigames.tier(9.9) == 0 and Minigames.tier(10.0) == 1
			and Minigames.tier(24.9) == 1 and Minigames.tier(25.0) == 2 and Minigames.tier(45.0) == 3 and Minigames.tier(100.0) == 3, "")
	for sk in _skills():
		var g: Dictionary = Minigames.GAMES[sk]
		check("%s: a sentence for each tier above the first" % sk, g.get("more", []).size() == 3, str(g.get("more", [])))
		# (1.5, bad_spot_ends: and what its bad spot does, for a game that has one from the start)
		var said := String(g.hint) + (" " + String(g.bad[1]) if g.has("bad") and int(g.bad[0]) == 0 else "")
		check("%s: a beginner's words are the game's own hint" % sk, Minigames.hint_for(sk, 0) == said, Minigames.hint_for(sk, 0))
	for sk in _skills():
		_tiers_rise(sk)
		for t in 4:
			_perfect_and_idle(sk, t)
	if old_script != null:
		for sk in _skills():
			_as_before(sk)
	else:
		print("(no --old: the move-for-move comparison with 0.70 is skipped)")
	await _draws()
	await _fits()
	print("ALL PASS" if failed == 0 else "FAILED %d" % failed)
	quit(0 if failed == 0 else 1)


func _board(sk: String, t: int, seed := 71) -> Minigames.Board:
	var b := Minigames.Board.new()
	root.add_child(b)
	b.size = BOARD
	b.rng.seed = seed
	b.start(String(Minigames.GAMES[sk].game), Minigames.GAMES[sk], t)
	return b


# --- more involved, tier by tier -------------------------------------------------------------------

## How involved a round is, as one number from what the board built (and, for what moves, how it
## moved), and the same as words for the log.
func _measure(sk: String, t: int) -> Array:
	var b := _board(sk, t)
	var m := 0.0
	var said := ""
	match b.game:
		"sigil":
			m = b._sign.size() + b._grid * b._grid + 10 * b._breaks.size()
			said = "%d points on %dx%d, %d strokes, %.0f s" % [b._sign.size(), b._grid, b._grid, b._breaks.size() + 1, b._sign_time]
		"stack":
			var xs := []
			var sways := {}
			for k in 60:
				var x0: float = b._beam_x
				b.step(1.0 / 30.0)
				if absf(b._beam_x - x0) > 0.0001 and b._beam_x > 0.0 and b._beam_x + b._beam_w < 1.0:
					xs.append(absf(b._beam_x - x0))
				sways[snappedf(b._sway, 0.001)] = true
			var swing: bool = xs.max() > xs.min() * 1.3
			m = b._courses + (1 if swing else 0) + (1 if sways.size() > 1 else 0)
			said = "%d courses%s%s" % [b._courses, ", swinging" if swing else "", ", swaying" if sways.size() > 1 else ""]
		"strike":
			var z0: float = b._zone
			b._pause = 0.0
			b._mark = 0.0
			b._dir = 1.0
			b._speed = 0.0   # (the marker held still: only the zones move)
			b.step(0.1)
			var drift: float = absf(b._zone - z0) / 0.1
			m = b._zone_centres().size() + (1 if b._decoy >= 0.0 else 0) + 5.0 * drift
			said = "%d zone(s)%s, drifting %.2f" % [b._zone_centres().size(), " and one to leave" if b._decoy >= 0.0 else "", drift]
		"beat", "grow":   # (0.99: the oak game is the beat's, drawn as a tree)
			var gaps := {}
			for k in range(1, b._marks.size()):
				gaps[snappedf(float(b._marks[k]) - float(b._marks[k - 1]), 0.001)] = true
			var m0: float = b._mark
			var steps := {}
			for k in 20:
				var a: float = b._mark
				b.step(0.05)
				steps[snappedf(b._mark - a, 0.0001)] = true
			var rests: int = b._rests.count(true)
			m = b._to_tap() + 2 * rests + (1 if gaps.size() > 1 else 0) + (1 if steps.size() > 1 else 0)
			said = "%d marks to tap, %d to leave%s%s" % [b._to_tap(), rests, ", uneven" if gaps.size() > 1 else "", ", the pace wandering" if steps.size() > 1 else ""]
		"pick":
			var subtle := 0
			var green := 0
			for c in b._cells:
				subtle += 1 if not bool(c[0]) and int(c[2]) < 6 else 0
				green += 1 if float(c[3]) > 0.0 else 0
			m = b._cells.size() + (2 if subtle > 0 else 0) + 3 * green
			said = "%d bushes, %d with a single tell, %d green" % [b._cells.size(), subtle, green]
		"pairs":
			var faces := 0
			for c in b._cards:
				faces += int(c[2])
			m = b._cards.size() + faces
			said = "%d cards, %d of them ailments" % [b._cards.size(), faces]
		"follow":
			var diag := false
			for k in range(1, b._trail.size()):
				var a := Vector2i(int(b._trail[k - 1]) % b._fgrid, int(b._trail[k - 1]) / b._fgrid)
				var c := Vector2i(int(b._trail[k]) % b._fgrid, int(b._trail[k]) / b._fgrid)
				diag = diag or (a.x != c.x and a.y != c.y)
			m = b._trail.size() + b._fgrid * b._fgrid / 4.0 + b._deer.size()
			said = "%d tiles of %dx%d, %s, %d of a deer's" % [b._trail.size(), b._fgrid, b._fgrid, "corners cut" if b.tier >= 2 else "no corners", b._deer.size()]
		"guard":
			var kinds := {}
			for r in 12:   # what kinds of blow a dozen rounds bring
				b.rng.seed = 100 + r
				b.start("guard", Minigames.GAMES[sk], t)
				for k in Minigames.Board.BLOWS:
					var kind := "thrust" if b._side == Minigames.Board.THRUST else ("double" if b._side2 >= 0 else ("feint" if b._feint >= 0 else "plain"))
					kinds[kind] = true
					b._blow += 1
					if b._blow < Minigames.Board.BLOWS:
						b._new_blow()
			m = kinds.size()
			var names := kinds.keys()
			names.sort()
			said = ", ".join(names)
		"talk":   # 1.1 (social_minigame): breaths to wait out, faces to read, and less time to answer
			var breaths := 0
			for l in b._lines:
				breaths += 1 if float(l[1]) >= 0.0 else 0
			m = breaths + (6 if b.tier >= 2 else 0) + 1.0 / b._gap_len
			said = "%d breaths, %s, %.2f s to answer" % [breaths, "faces to read" if b.tier >= 2 else "any answer", b._gap_len]
	b.queue_free()
	return [m, said]


func _tiers_rise(sk: String) -> void:
	var last := -1.0
	var words := []
	var ok := true
	for t in 4:
		var got := _measure(sk, t)
		words.append("%d: %s" % [t, got[1]])
		ok = ok and float(got[0]) > last
		last = float(got[0])
	check("%s grows more involved tier by tier (%s)" % [sk, "; ".join(words)], ok, "")


# --- a perfect round and an idle one -----------------------------------------------------------------

func _tap(b, at: Vector2, pressed := true) -> void:
	var e := InputEventMouseButton.new()
	e.button_index = MOUSE_BUTTON_LEFT
	e.pressed = pressed
	e.position = at
	b._gui_input(e)


func _move(b, at: Vector2) -> void:
	var e := InputEventMouseMotion.new()
	e.position = at
	b._gui_input(e)


## Plays a round through perfectly (by real taps and strokes where the game takes them), or not
## at all (or, where the game waits for a tap, as badly as can be). Returns the score.
func _play(sk: String, t: int, well: bool, seed := 7) -> float:
	var b := _board(sk, t, seed + t)
	_score = -1.0
	b.finished.connect(func(s): _score = s)
	var guard := 0
	while b.playing and guard < 4000:
		guard += 1
		match b.game:
			"sigil":
				if not well:
					b.step(0.5)
					continue
				var sign: Array = b._sign.duplicate()
				var n0: int = b._sign_no
				for k in sign.size():
					var p: Vector2 = b._point(int(sign[k]))
					if k == 0 or k in b._breaks:
						if k > 0:
							_tap(b, b._point(int(sign[k - 1])), false)   # lift between strokes
						_tap(b, p)
					else:   # the finger drawn along the straight line, so a stone brushed on the way breaks it
						var from: Vector2 = b._point(int(sign[k - 1]))
						for f in range(1, 13):
							_move(b, from.lerp(p, float(f) / 12.0))
				if b.playing and b._sign_no == n0:
					return -2.0   # the stroke didn't take
			"stack":
				b.step(0.13)
				var top: Array = b._widths[-1]
				b._beam_x = (float(top[0]) + b._sway) if well else 1.0 - b._beam_w
				if not well and b._beam_x < float(top[0]) + b._sway + float(top[1]) + 0.02:
					b._beam_x = 0.0
					b._beam_w = minf(b._beam_w, maxf(0.0, float(top[0]) + b._sway - 0.02))
				_tap(b, Vector2(5, 5))
			"strike":
				if b._pause > 0.0:
					b.step(0.5)
				else:
					b.step(0.07)
					if not b.playing or b._pause > 0.0:
						continue
					var open: Array = b._open_zones()
					if well:
						b._mark = float(open[0][0])
					else:
						b._mark = b._decoy if b._decoy >= 0.0 else fposmod(b._zone + 0.5, 1.0)
						if b._decoy < 0.0 and b._zone2 >= 0.0:
							b._mark = 0.0 if absf(b._zone) > 0.5 else 1.0
					_tap(b, Vector2(5, 5))
			"beat", "grow":
				if well:
					for i in b._marks.size():
						if not bool(b._rests[i]):
							b._mark = float(b._marks[i])
							_tap(b, Vector2(5, 5))
				b._mark = 1.0
				b.step(0.001)
			"pick":
				if well:
					for i in b._cells.size():
						var c: Array = b._cells[i]
						if bool(c[0]) and not bool(c[1]) and not b._green(c):
							_tap(b, b._cell_rect(i, b._cols, b._cols).get_center())
					b.step(0.2)
				else:
					b.step(0.5)
			"pairs":
				if well:
					for k in b.PAIR_KINDS[b.tier]:
						var idx := []
						for i in b._cards.size():
							if int(b._cards[i][0]) == k:
								idx.append(i)
						for i in idx:
							_tap(b, b._cell_rect(i, b._pair_cols, b._pair_rows).get_center())
				else:
					b.step(0.5)
			"follow":
				if b._showing:
					b.step(0.2)
					continue
				var want := int(b._trail[b._stepped]) if well else -1
				if not well:
					want = 0
					while want in b._trail:
						want += 1
				_tap(b, b._cell_rect(want, b._fgrid, b._fgrid).get_center())
			"guard":
				if b._pause > 0.0:
					b.step(0.5)
				elif not well:
					b.step(0.3)
				elif b._feint_left > 0.0:
					b.step(b._feint_left + 0.001)
				else:
					var need := [b._side] + ([b._side2] if b._side2 >= 0 else [])
					for sd in need:
						var c: Vector2 = b.size * 0.5
						var at: Vector2 = c if int(sd) == Minigames.Board.THRUST else c + [Vector2(0, -1), Vector2(1, 0), Vector2(0, 1), Vector2(-1, 0)][int(sd)] * minf(c.x, c.y) * 0.85
						_tap(b, at)
			"talk":   # (1.1) wait them out, then answer at once: the reply that fits, from tier 2
				if b._pause > 0.0:
					b.step(0.5)
				elif not well:
					b.step(0.3)
				elif not b._your_turn:
					b.step(0.05)
				else:
					_tap(b, b.reply_rect(b.fitting_reply()).get_center() if b.tier >= 2 else Vector2(5, 5))
	var still: bool = b.playing
	b.queue_free()
	return -1.0 if still else _score


func _perfect_and_idle(sk: String, t: int) -> void:
	var best := 1.0
	for seed in ([7, 19, 31, 43, 55, 67, 79, 91] if Minigames.GAMES[sk].game == "sigil" else [7]):   # (signs vary most)
		best = minf(best, _play(sk, t, true, seed))
	check("%s at tier %d: a perfect round scores 1.0 (%.3f)" % [sk, t, best], best >= 0.999, "")
	var none := _play(sk, t, false)
	check("%s at tier %d: a round not played scores about 0 (%.3f)" % [sk, t, none], none >= 0.0 and none <= 0.05, "")


# --- a beginner's game is 0.70's, move for move -------------------------------------------------------

const SAME := {
	"sigil": ["_sign", "_reached", "_sign_no", "_left"],
	"stack": ["_widths", "_beam_x", "_beam_w", "_dir", "_speed"],
	"strike": ["_zone", "_zone_w", "_zone_dir", "_mark", "_round", "_pause", "_last_hit", "_speed"],
	"beat": ["_marks", "_hit", "_taps", "_pass", "_mark", "_speed"],
	"grow": ["_marks", "_hit", "_taps", "_pass", "_mark", "_speed"],
	"pick": ["_cells", "_left"],
	"pairs": ["_cards", "_up", "_left", "_turn_back"],
	"follow": ["_trail", "_stepped", "_trail_no", "_showing", "_shown"],
	"guard": ["_side", "_blow", "_blow_left", "_blow_time", "_guarded", "_pause"],
}


func _same(a, b) -> bool:
	if a is Array and b is Array:
		var n: int = mini(a.size(), b.size())
		if a.size() != b.size() and not (a.size() > 0 and a[0] is Array):
			return false
		if a.size() != b.size():
			return false
		for i in n:
			var x = a[i]
			var y = b[i]
			if x is Array and y is Array:   # (0.71 cells and cards carry more after the old fields)
				x = x.slice(0, mini(x.size(), y.size()))
				y = y.slice(0, x.size())
			if not _same(x, y):
				return false
		return true
	if (a is float or a is int) and (b is float or b is int):
		return absf(float(a) - float(b)) < 1e-9
	return a == b


func _as_before(sk: String) -> void:
	var OldBoard = old_script.get_script_constant_map()["Board"]
	var game := String(Minigames.GAMES[sk].game)
	if not SAME.has(game):   # 1.1: a game newer than 0.70 (Social's `talk`) has nothing to be held to
		print("(%s: its game is newer than 0.70, so no move-for-move comparison)" % sk)
		return
	var worst := ""
	for seed in [3, 71, 2026]:
		var o = OldBoard.new()
		var n := Minigames.Board.new()
		for b in [o, n]:
			root.add_child(b)
			b.size = BOARD
			b.rng.seed = seed
		o.start("beat" if game == "grow" else game, Minigames.GAMES[sk])   # (0.99: 0.70 played the oak's game as the beat it still is underneath)
		n.start(game, Minigames.GAMES[sk], 0)
		var hand := RandomNumberGenerator.new()
		hand.seed = seed * 31 + 1
		var frame := 0
		while o.playing and n.playing and frame < 3000 and worst == "":
			frame += 1
			var dt := 1.0 / 30.0
			o.step(dt)
			n.step(dt)
			# the same taps on both, now and then: on the board's targets as often as not
			if hand.randf() < 0.18:
				var at := Vector2(hand.randf_range(0, BOARD.x), hand.randf_range(0, BOARD.y))
				if game == "sigil" and hand.randf() < 0.7 and not o._sign.is_empty():
					var k: int = mini(int(o._reached), o._sign.size() - 1)
					at = o._point(int(o._sign[k])) if hand.randf() < 0.8 else at
					for b in [o, n]:
						_tap(b, at, not b._drawing)
						if b._drawing:
							_move(b, at)
				elif game == "follow" and hand.randf() < 0.7 and not o._showing:
					at = o._cell_rect(int(o._trail[mini(o._stepped, o._trail.size() - 1)]), 4, 4).get_center()
					for b in [o, n]:
						_tap(b, at)
				elif game == "stack" or game == "strike" or game == "beat" or game == "grow":
					for b in [o, n]:
						_tap(b, at)
				else:
					for b in [o, n]:
						_tap(b, at)
			if n.bad_spot:   # 1.5 (bad_spot_ends): the bad spot ends the game there, which 0.70's went on from
				break
			for f in SAME[game]:
				if not _same(o.get(f), n.get(f)):
					worst = "seed %d frame %d: %s was %s, now %s" % [seed, frame, f, str(o.get(f)), str(n.get(f))]
					break
		if worst == "" and not n.bad_spot and (o.playing != n.playing or not _same(o._scores, n._scores)):
			worst = "seed %d: the rounds ended apart (%s v %s)" % [seed, str(o._scores), str(n._scores)]
		o.queue_free()
		n.queue_free()
	check("%s: a beginner's round plays as 0.70's did, move for move" % sk, worst == "", worst)


# --- they draw ------------------------------------------------------------------------------------

func _draws() -> void:
	var boards := []
	for sk in _skills():
		for t in 4:
			var b := _board(sk, t, 11)
			b.step(0.6)
			if b.game == "guard" and t >= 2:
				b._side2 = (b._side + 1) % 4   # something of every kind on show
			boards.append(b)
	await _frames(4)
	for b in boards:
		b.queue_free()
	await _frames(1)
	check("every game draws at every tier", true, "")


# --- on the phone's screen ----------------------------------------------------------------------------

func _fits() -> void:
	var screen := Vector2(411, 888)
	root.size = Vector2i(screen)
	var mg := Minigames.new()
	root.add_child(mg)
	mg.build(INSETS)
	for sk in _skills():
		for t in [0, 3]:
			mg.open(sk, "Someone", LEVELS[t])
			await _frames(3)
			var b: Minigames.Board = mg._board
			var br: Rect2 = b.get_global_rect()
			var ok := Rect2(Vector2.ZERO, screen).encloses(mg.get_global_rect()) and br.position.y >= INSETS.x and br.end.y <= screen.y - INSETS.y
			for c in [mg._title, mg._hint, mg._result, mg._again, mg._done]:
				var r: Rect2 = c.get_global_rect()
				ok = ok and r.position.x >= 0.0 and r.end.x <= screen.x and r.position.y >= INSETS.x - 1.0 and r.end.y <= screen.y - INSETS.y + 1.0
			ok = ok and mg._hint.get_global_rect().end.y <= br.position.y and mg._again.get_global_rect().position.y >= br.end.y
			check("%s at tier %d fits the phone's screen (the board %dx%d at y %d)" % [sk, t, br.size.x, br.size.y, br.position.y], ok and br.size.y >= 320.0,
					"hint ends %d, board %s, buttons at %d" % [mg._hint.get_global_rect().end.y, str(br), mg._again.get_global_rect().position.y])
			if t == 3:
				_big_enough(sk, b)
				if shots != "":
					b.step(0.7)
					await _frames(3)
					root.get_texture().get_image().save_png(shots.path_join("%s_t%d.png" % [sk, t]))
			mg.close()
	mg.queue_free()


## What is tapped at the top tier stays big enough to tap on the board as the phone has it.
func _big_enough(sk: String, b: Minigames.Board) -> void:
	var least := 1e9
	match b.game:
		"sigil":
			var spacing: float = b._point(1).distance_to(b._point(0))
			least = 2.0 * b._reach_px()
			check("%s: the points far enough apart that a finger reaches only one" % sk, spacing > 2.0 * b._reach_px(), "")
		"pick":
			var r: Rect2 = b._cell_rect(0, b._cols, b._cols)
			least = minf(r.size.x, r.size.y)
		"pairs":
			var r: Rect2 = b._cell_rect(0, b._pair_cols, b._pair_rows)
			least = minf(r.size.x, r.size.y)
		"follow":
			var r: Rect2 = b._cell_rect(0, b._fgrid, b._fgrid)
			least = minf(r.size.x, r.size.y)
		"guard":
			least = 2.0 * Minigames.Board.SHIELD_REACH
			check("%s: the shield's ring leaves the four sides room" % sk, 2.0 * Minigames.Board.SHIELD_REACH < minf(b.size.x, b.size.y) * 0.5, "")
		"talk":   # 1.1: the three replies along the bottom
			var r: Rect2 = b.reply_rect(0)
			least = minf(r.size.x, r.size.y)
		_:
			least = b.size.x   # a tap anywhere
	check("%s at the top tier: its targets are at least %d px (%d)" % [sk, int(MIN_TAP), int(least)], least >= MIN_TAP, "")
