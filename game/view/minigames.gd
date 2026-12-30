extends Control
## Lesson minigames (0.25, playtest: "learning skills I can't do is boring. Maybe a minigame to
## make it faster? A minigame for each skill"). While someone is teaching the player and
## the player is only standing by, a round of practice can be played on the screen; how
## well it goes becomes lesson time at once (the `practise` command: Sim.practise). Magic
## and construction first; a skill with no game here is learned as before.
##
##  - magic, "sigil": a sign is shown on a grid of nine points. Trace it in order, in one
##    stroke, before it fades. Three signs a round.
##  - construction, "stack": a wall goes up a course at a time. Each beam slides across; tap
##    to set it down. What overhangs is lost, and the next beam is as wide as what's left. A round
##    is scored by how high the wall gets (1.1), not how wide it stays.
##
## 1.5 (bad_spot_ends; the designer: "Hitting the bad spot in minigames (dull red for smithing, knot for
## crafting, etc) should end the minigame with whatever xp you've got to that point"): the spot a game
## says to leave (`bad`: from which tier it is there, and the words) ends the game when it is hit: the
## dull red, the smoke, the knot, another archer's target, a stone in the row, a knocked pail, a bad or
## green bush, a deer's track, and a feint. It scores what was done so far out of the whole game; the
## lesson goes on (Again). A plain miss costs what it did.
##
## The games are the screen's own (their chance is not the world's: nothing here touches
## world.rng). `round_done(score)` is emitted with 0..1; main.gd turns it into the lesson.
##
## 0.71: every game has four tiers by the player's level in the skill (`tier`, `TIER_AT`): a
## beginner's is the game as it always was; each tier past it adds something to read, said in
## the skill's own words (`more`). A round takes about as long at every tier.

signal round_done(score: float)
signal closed

const Palette := preload("res://view/palette.gd")
const UI := preload("res://view/ui_theme.gd")
const Sound := preload("res://view/sound.gd")

## skill -> the game it is practised with, and that game's own words. Several skills share a
## mechanic with different words (a smith strikes while the iron is hot; a cook takes the pot
## off at the right moment). 1.1 (social_minigame): Social has one too, `talk` (it had none: it was
## learned in company only, and a chat still counts as practising in a Social lesson).
const GAMES := {
	"magic": {"game": "sigil", "name": "Trace the sign", "hint": "Start at the bright point and draw through the others in order, without lifting, before the sign fades.",
			"more": ["Longer signs now.", "Sixteen stones, and longer signs.",
				"Sixteen stones, and some signs come in two strokes: finish one, lift, and start the next at its bright stone."]},
	"calligraphy": {"game": "sigil", "name": "Trace the letters", "hint": "Start at the bright point and draw the stroke through the others in order, without lifting the pen, before the ink dries.",
			"scene": "parchment",   # 0.68; 0.69.1: on parchment, in ink (the sign's game, not its night sky)
			"more": ["Longer letters now.", "Sixteen points, and longer letters.",
				"Sixteen points, and some letters take two strokes: finish one, lift the pen, and start the next at its red point."]},
	"construction": {"game": "stack", "name": "Raise the wall", "hint": "Tap to set each beam down. What hangs over the edge is sawn off. The higher the wall, the better.",
			"more": ["The beam swings on its rope: its pace comes and goes.", "A swinging beam, and a taller wall: nine courses.",
				"A swinging beam, nine courses, and the wind sways the wall: set each beam where the wall is now."]},
	"smithing": {"game": "strike", "name": "Strike while it's hot", "hint": "The hammer swings along the bar. Tap when it's over the glowing iron. The iron cools and narrows with every blow.",
			"zone": "f08a2a", "marker": "5a5a5a", "rounds": 6, "scene": "forge",
			"bad": [1, "Strike it and the game ends there."],
			"more": ["A dull red spot is too cool to work: don't strike it.", "Two hot spots each heat: strike both. Leave the dull red.",
				"Two hot spots each heat, and they wander as the iron turns. Leave the dull red."]},
	"cooking": {"game": "strike", "name": "Off the fire", "hint": "The pot heats along the bar. Tap to take it off while it's just done: not raw, not burnt.",
			"zone": "c9a23a", "marker": "b0402a", "rounds": 5, "scene": "pot",
			"bad": [1, "Take one off in the smoke and the game ends there."],
			"more": ["Where it smokes, it's catching: don't take it off there.", "Two dishes each time: take each off at its gold, never where it smokes.",
				"Two dishes, never where it smokes, and the fire flares and dies, moving the moment."]},
	"crafting": {"game": "strike", "name": "Cut to the mark", "hint": "The blade runs along the piece. Tap to cut when it's on the mark.",
			"zone": "8a5a2b", "marker": "3a3a3a", "rounds": 5, "scene": "bench",
			"bad": [1, "Cut the knot and the game ends there."],
			"more": ["Cut at the dark knot and the piece splits: miss it.", "Two marks on each piece: cut at both, never at the knot.",
				"Two marks, a knot to miss, and the piece shifts on the bench."]},
	"ranged": {"game": "strike", "name": "Loose", "hint": "The target drifts. Tap to loose when your aim crosses it.",
			"zone": "a04040", "marker": "2a2a2a", "rounds": 5, "moving": true, "scene": "range",
			"bad": [1, "Hit it and the game ends there."],
			"more": ["The white target is another archer's: leave it.", "Two targets: loose at each. Leave the white one.",
				"Two targets, quicker on the wind. Leave the white one."]},
	"farming": {"game": "beat", "name": "Sow the row", "hint": "Your hand moves down the furrow. Tap as it passes each mark to drop a seed there: even spacing grows best.",
			"marks": 7, "passes": 2, "scene": "furrow",
			"bad": [2, "Drop one there and the game ends."],
			"more": ["The good soil comes in patches: the marks fall unevenly.", "Uneven marks, and stones in the row: no seed on a stone.",
				"Uneven marks, stones, a longer row, and your hand's pace wanders."]},
	# 0.99 (oak_minigame; the designer: "a tree (no tools in the background), encouraging shoots to grow
	# out of it, the moving line running vertically instead of horizontally"): its own game, `grow`.
	# The beat's timing underneath (marks, reach, rests, passes, the score), but up an oak: the song
	# rises from the roots to the crown, a bright band climbing the trunk; a note as it meets a bud
	# coaxes a shoot out of the bark (longer and greener the truer the note). Meadow and sky behind.
	"oaksinging": {"game": "grow", "name": "Sing with the tree", "hint": "Your song rises through the oak from its roots. Tap as it reaches each bud to coax a shoot out of the bark: the truer the note, the longer the shoot.",
			"marks": 6, "passes": 2, "scene": "oak",
			"bad": [2, "Sing at a knot and the game ends there."],
			"more": ["The buds aren't evenly spaced now: watch each one.", "Uneven buds, and skip a knot in the bark: a note there jars the song.",
				"Uneven buds, knots to skip, more of them, and your breath wanders."]},
	"animal_handling": {"game": "beat", "name": "Milk in time", "hint": "Tap as the marker passes each mark. A steady hand keeps the goat calm.",
			"marks": 6, "passes": 2, "scene": "milk",
			"bad": [2, "Squeeze at one and the game ends there."],
			"more": ["Her rhythm isn't even now: watch each pail.", "An uneven rhythm, and skip a pail knocked over: a squeeze then sets her kicking.",
				"Uneven, knocked pails to skip, more of them, and she fidgets: your pace wanders."]},
	"foraging": {"game": "pick", "name": "Good from bad", "hint": "Tap every bush with plain red berries. Leave the ones with pale spots: those are the kind that make you ill.",
			"bad": [0, "Pick a bad one and the game ends there."],
			"more": ["Some bad bushes hide it: one spotted berry is enough.", "More bushes, and one spotted berry is enough.",
				"More bushes, one spot is enough, and green bushes ripen as you watch: leave them green, pick them red."]},
	"medicine": {"game": "pairs", "name": "The right remedy", "hint": "Each ailment has its remedy: woundwort for a cut, a berry cordial for a fever, a binding for a broken bone, moonberries for a troubled mind. Turn two over at a time and find each pair.",
			"more": ["Five pairs now: charcoal for a poison too.", "Six pairs now: charcoal for a poison, a fever draught for a chill.",
				"Six pairs, charcoal for a poison and a fever draught for a chill, and each ailment shows itself now: match it to its remedy."]},
	"hunting": {"game": "follow", "name": "Follow the trail", "hint": "Watch where the tracks go. When they've faded, tap the same tiles in the same order.",
			"bad": [3, "Step on one and the game ends there."],
			"more": ["Longer trails.", "A wider wood, longer trails, and it cuts corners.",
				"A wider wood, trails that cut corners, and a deer crossed it too: its split hoofprints aren't your quarry."]},
	# 1.1 (social_minigame; the designer: "A practice minigame for Social (it has none)"): `talk`, by a
	# hearth. Someone tells you something; let them finish, then answer while they look to you: soon,
	# never over them, never leaving it to go quiet. Higher tiers add a breath to wait out (they stop,
	# a hand still raised), then a face to read and the reply to fit it (laugh, comfort, or soothe), then
	# a quicker tongue and less waiting. Ties and cost: the board's clock, taps, and scores, as the
	# other games; the same `practise {score}` (Sim.practise); a few rects a frame.
	"social": {"game": "talk", "name": "Read the room", "hint": "Let them finish. When they stop and look to you, tap to answer: soon, but never over them.",
			"scene": "hearth",
			"more": ["Sometimes they stop only for breath, a hand still raised: wait for the real pause.",
				"A breath to wait out, and read their face: laugh with a smile, comfort a frown, and soothe a scowl.",
				"Breaths to wait out, faces to read, and they talk faster and wait less for you."]},
	"melee": {"game": "guard", "name": "Guard", "hint": "The blow comes from the side that lights. Tap that side before the ring closes.",
			"bad": [1, "Guard against a feint and the game ends there."],
			"more": ["A pale flicker is a feint: wait for the real blow.", "Feints, and blows from two sides at once: guard both.",
				"Feints, blows from two sides, and a thrust straight on: tap your shield."]},
}

## 0.71 (playtest: "MINIGAME COMPLEXITY should rise with level like the magic game's, not just
## speed"): a game grows more involved with the player's level in the skill, in four tiers.
## Below TIER_AT[0] it is the game as it always was (a beginner's); each threshold passed adds
## something to read (longer signs, a second target, a thing to leave alone, a feint...), said
## in the skill's own words (`more`, one sentence a tier, after the hint). Thresholds are low:
## teachers better than 45 are rare, and a round is only played with one.
const TIER_AT := [10.0, 25.0, 45.0]


## The tier (0..3) a level in the skill plays at.
static func tier(level: float) -> int:
	var t := 0
	for at in TIER_AT:
		if level >= float(at):
			t += 1
	return t


## What the game says how to play it at a tier: its hint, and what that tier adds.
static func hint_for(skill: String, t: int) -> String:
	var g: Dictionary = GAMES.get(skill, {})
	var more: Array = g.get("more", [])
	var words := String(g.get("hint", ""))
	if t > 0 and t <= more.size():
		words += " " + String(more[t - 1])
	var bad: Array = g.get("bad", [])
	if not bad.is_empty() and t >= int(bad[0]):   # 1.5 (bad_spot_ends)
		words += " " + String(bad[1])
	return words


var _board: Board
var _title: Label
var _hint: Label
var _result: Label
var _again: Button
var _tap_first := true   # the next round waits for "Tap to start" (only a lesson's first)
var _done: Button
var _lesson_words: Label   # 1.0 (designer: "Show a total lesson length progress bar somewhere in the minigame (and label it)")
var _lesson_bar: ProgressBar
var _game := ""
var _skill := ""
var _tier := 0


static func has_game(skill: String) -> bool:
	return GAMES.has(skill)


static func game_name(skill: String) -> String:
	return String(GAMES.get(skill, {}).get("name", ""))


func build(insets: Vector2) -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	theme = UI.make()
	var dim := ColorRect.new()
	dim.color = Palette.BG
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(dim)
	var margin := MarginContainer.new()
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	margin.add_theme_constant_override("margin_left", 14)
	margin.add_theme_constant_override("margin_right", 14)
	margin.add_theme_constant_override("margin_top", int(14 + insets.x))
	margin.add_theme_constant_override("margin_bottom", int(14 + insets.y))
	add_child(margin)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 10)
	margin.add_child(box)
	_title = UI.label("", 22, Palette.HEARTH)
	box.add_child(_title)
	_hint = UI.label("", 14, Palette.TEXT)
	box.add_child(_hint)
	_lesson_words = UI.label("", 14, Palette.MUTED)
	box.add_child(_lesson_words)
	_lesson_bar = ProgressBar.new()
	_lesson_bar.show_percentage = false
	_lesson_bar.custom_minimum_size = Vector2(0, 8)
	_lesson_bar.max_value = 1.0
	_lesson_bar.step = 0.0
	_lesson_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var track := StyleBoxFlat.new()
	track.bg_color = Palette.BORDER
	_lesson_bar.add_theme_stylebox_override("background", track)
	var fill := StyleBoxFlat.new()
	fill.bg_color = Palette.PROGRESS   # (progress bars are blue)
	_lesson_bar.add_theme_stylebox_override("fill", fill)
	box.add_child(_lesson_bar)
	_board = Board.new()
	_board.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_board.finished.connect(_on_finished)
	box.add_child(UI.panel("", _board, true))
	_result = UI.label("", 16, Palette.GOOD)
	_result.custom_minimum_size = Vector2(0, 48)
	box.add_child(_result)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	box.add_child(row)
	_again = UI.button("Again", func(): _start())
	_done = UI.button("Done", func(): close())
	for b in [_again, _done]:
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(b)
	hide()


## `level`: the player's level in the skill (0.71: it sets how involved the round is). `tap_first`:
## the first round waits for "Tap to start" (1.0: only a lesson's first game; the screen says which).
func open(skill: String, teacher_name: String, level := 0.0, tap_first := true) -> void:
	_tap_first = tap_first
	_skill = skill
	if not GAMES.has(skill):
		return
	var g: Dictionary = GAMES[skill]
	_game = String(g.game)
	_tier = tier(level)
	_title.text = "%s · with %s" % [g.name, teacher_name]
	_hint.text = hint_for(skill, _tier)
	show()
	_start()


func _start() -> void:
	_result.text = ""
	_again.disabled = true
	_board.start(_game, GAMES[_skill], _tier)
	# 0.99.1: the game waits for a tap, so its words above can be read first. 1.0 (the designer: "should
	# only appear on the first minigame of the lesson... they don't need to read them after the first
	# one"): only the lesson's first game; Again, and the games after, start at once.
	_board.waiting = _tap_first
	_tap_first = false
	_board.queue_redraw()


func close() -> void:
	_board.stop()
	hide()
	closed.emit()


func _on_finished(score: float) -> void:
	_again.disabled = false
	Sound.sfx("sheet_close", 0.0, 0.04)
	round_done.emit(score)


## 1.5 (bad_spot_ends): whether the game just played was ended by its bad spot.
func cut_short() -> bool:
	return _board != null and _board.bad_spot


## 1.0: how far the whole lesson is (0..1) and what is left of it in words ("About 3 games left"),
## above the board; `share` < 0 hides it.
func set_lesson(share: float, words: String) -> void:
	_lesson_words.visible = share >= 0.0
	_lesson_bar.visible = share >= 0.0
	_lesson_words.text = "Lesson · %s" % words if words != "" else "Lesson"
	_lesson_bar.value = clampf(share, 0.0, 1.0)


## What came of the round, said under the board (main.gd knows what the lesson made of it).
func say(text: String, colour: Color, can_go_on: bool) -> void:
	_result.text = text
	_result.add_theme_color_override("font_color", colour)
	_again.disabled = not can_go_on


## The board every game is drawn and played on. One game at a time: `game` names the
## mechanic, `opts` its words and numbers from GAMES.
class Board extends Control:
	signal finished(score: float)

	const Palette := preload("res://view/palette.gd")
	const UI := preload("res://view/ui_theme.gd")

	var game := ""
	var opts := {}
	var tier := 0                  # 0.71: how involved the round is (Minigames.tier of the player's level)
	var playing := false
	var waiting := false           # 0.99.1 (the designer: "we need 'tap to start'"): set by the screen; the first tap begins the round
	var rng := RandomNumberGenerator.new()
	var _flash := 0.0
	var bad_spot := false   # 1.5: the spot to leave ended this game
	var _scores: Array = []
	var _t := 0.0

	# sigil
	const SIGNS := 3
	const SIGN_SECONDS := 7.0
	var _sign: Array = []          # the points of the sign, in order (indices 0..8)
	var _reached := 0
	var _sign_no := 0
	var _left := 0.0
	var _drawing := false
	var _finger := Vector2.ZERO
	# 0.71: the sign grows with the tier (SIGN_LONGER more points a tier, a 4 x 4 field from
	# tier 2, two strokes from tier 3); a beginner's is the 3 x 3 of five to seven points.
	const SIGN_LONGER := [0, 1, 2, 3]
	const SIGN_GRID := [3, 3, 4, 4]
	const SIGN_TIME := [7.0, 7.0, 8.0, 9.0]
	var _grid := 3                 # points a side
	var _breaks: Array = []        # indices into _sign where a new stroke begins (tier 3)
	var _sign_time := SIGN_SECONDS

	# stack
	const COURSES := 7
	var _widths: Array = []        # [left, width] of each course set down, bottom first (fractions of the board)
	var _beam_x := 0.0
	var _beam_w := 0.0
	var _dir := 1.0
	var _speed := 0.0
	var _courses := COURSES        # 0.71: nine from tier 2
	var _sway := 0.0               # 0.71: the wall's lean in the wind at tier 3 (a fraction of the board)

	# strike: a marker sweeps a bar; tap when it's over the zone
	var _zone := 0.5               # the zone's centre (0..1)
	var _zone_w := 0.2
	var _zone_dir := 1.0
	var _mark := 0.0               # the marker
	var _round := 0
	var _pause := 0.0              # a beat after a blow, showing where it landed
	var _last_hit := -1.0          # where the last blow fell (0..1), or -1
	# 0.71: a second zone to strike in the same blow (tier 2+), a spot to leave alone (tier 1+),
	# and from tier 3 they all drift (ranged's, always drifting, drift faster).
	var _zone2 := -1.0             # the second zone's centre, or -1
	var _zone2_dir := 1.0
	var _decoy := -1.0             # the spot to leave's centre, or -1
	var _decoy_dir := 1.0
	var _struck: Array = [false, false]   # each zone struck this blow
	var _hits: Array = []          # where this blow's taps fell
	# 1.1 (arrows_stick; the designer: "The ranged practice game with two targets: arrows that hit stay
	# stuck in the targets"): on the range, each arrow that hits stays in the target it hit for the rest
	# of the round, moving with it as it drifts and as it is set up anew each blow: per target (0 the
	# first, 1 the second), [across, down] as shares of the target's radius. View only: the score is
	# unchanged. Ties and cost: the strike's own zones and draw; a few circles a frame.
	var _stuck: Array = [[], []]

	# beat: tap as the marker passes each mark
	var _marks: Array = []         # the marks' places (0..1)
	var _taps: Array = []          # where each tap fell this pass
	var _pass := 0
	var _hit: Array = []           # per mark this pass: the quality of the tap that took it (0..1), or -1
	var _reach: Array = []         # 0.71: per mark, how near a tap must fall (half the gap; uneven marks, nearer)
	var _rests: Array = []         # 0.71: per mark this pass, one to leave (a stone, a knocked pail: tier 2+)
	# grow (0.99): the shoots coaxed out so far, every pass: [mark, quality 0..1, the clock when sung]
	var _shoots: Array = []

	# pick: tap the good, leave the bad
	const PICK_SECONDS := 9.0
	var _cells: Array = []         # [good: bool, tapped: bool, spotted berries (of 6), ripe at (seconds; 0 ripe), picked green]
	const PICK_COLS := 4
	var _cols := PICK_COLS         # 0.71: five a side from tier 2
	var _pick_time := PICK_SECONDS

	# pairs
	const PAIR_SECONDS := 28.0
	var _cards: Array = []         # [kind, state, face] state: 0 down, 1 up (this turn), 2 matched; face 1 the ailment (tier 3)
	# 0.71: more pairs with the tier, each a remedy (and from tier 3, an ailment to match it to)
	const PAIR_KINDS := [4, 5, 6, 6]
	const PAIR_TIME := [28.0, 32.0, 36.0, 40.0]
	var _pair_cols := 4
	var _pair_rows := 2
	var _pair_time := PAIR_SECONDS
	var _up: Array = []            # indices turned up this turn
	var _turn_back := 0.0

	# follow
	var _trail: Array = []         # the tiles of the trail, in order (indices on a 4 x 4 grid)
	var _shown := 0.0              # seconds into showing it
	var _stepped := 0              # how many the player has got right
	var _trail_no := 0
	var _showing := true
	const TRAILS := 2
	const START_GLOW := Color("f5d76e")   # 0.91.1: the trail's first tile on your turn (gold, never red)
	const STEP_SECONDS := 0.55
	# 0.71: longer trails, a wider wood whose trail cuts corners (tier 2+), a deer's beside it (tier 3)
	const TRAIL_LONGER := [0, 1, 2, 2]
	var _fgrid := 4
	var _deer: Array = []          # the other beast's tiles, in time with the trail (tier 3), never on it

	# guard
	const BLOWS := 8
	var _side := 0                 # 0 up, 1 right, 2 down, 3 left
	var _blow := 0
	var _blow_left := 0.0
	var _blow_time := 1.0
	var _guarded := -1             # the side last tapped, while the result shows
	# 0.71: a feint first (tier 1+), a blow from two sides at once (tier 2+), a thrust straight on
	# at the shield (side 4, tier 3)
	const THRUST := 4
	const SHIELD_REACH := 58.0     # a tap this near the middle guards a thrust
	const FEINT_SECONDS := 0.45
	var _side2 := -1
	var _feint := -1
	var _feint_left := 0.0
	var _got: Array = []           # the sides guarded this blow

	# talk (1.1, social_minigame): they talk, you answer in the pause after
	const TALK_LINES := 6
	const TALK_GAP := [1.3, 1.2, 1.2, 0.85]    # how long they wait for your answer, by tier (s)
	const TALK_GRACE := 0.4                    # an answer this soon after they stop is as good as it gets
	const TALK_BREATHS := [0, 2, 3, 4]         # how many of the lines have a breath in them, by tier
	const TALK_BREATH := 0.55                  # a breath (s): they stop, a hand still raised
	const TALK_PACE := [1.0, 1.0, 1.0, 1.35]   # how fast they talk, by tier
	const TALK_REPLIES := ["Laugh", "Comfort", "Soothe"]   # to a glad face, a low one, and a cross one (tier 2+)
	const TALK_WRONG := 0.2                    # a reply on time that doesn't fit their face
	const TALK_SAID := 0.7                     # the beat after an answer, showing how it went (s)
	var _lines: Array = []         # per line: [seconds of talk, the breath at (seconds into it, or -1), mood 0 glad 1 low 2 cross]
	var _line := 0
	var _spoken := 0.0             # seconds into the line's talk
	var _breathing := 0.0          # seconds of the breath left (the talk held), else 0
	var _breathed := false         # this line's breath taken
	var _your_turn := false        # they've stopped and look to you
	var _gap := 0.0                # seconds of your turn left
	var _gap_len := 1.3
	var _answer := -2              # what came of the line: -2 not yet, -1 cut in, -3 left too long, else the reply given
	var _answer_q := 0.0

	func _ready() -> void:
		mouse_filter = Control.MOUSE_FILTER_STOP
		custom_minimum_size = Vector2(0, 320)
		clip_contents = true   # the scenes' grass and grain run to the edge, not past it
		rng.randomize()

	func start(p_game: String, p_opts: Dictionary = {}, p_tier := 0) -> void:
		game = p_game
		opts = p_opts
		tier = clampi(p_tier, 0, 3)
		playing = true
		_scores = []
		_flash = 0.0
		bad_spot = false
		_t = 0.0
		match game:
			"sigil":
				_sign_no = 0
				_grid = int(SIGN_GRID[tier])
				_sign_time = float(SIGN_TIME[tier])
				_new_sign()
			"stack":
				_widths = [[0.2, 0.6]]
				_courses = COURSES + (2 if tier >= 2 else 0)
				_sway = 0.0
				_next_beam()
			"strike":
				_round = 0
				_stuck = [[], []]
				_new_strike()
			"beat", "grow":
				_pass = 0
				_shoots = []
				_marks = []
				var n := int(opts.get("marks", 6)) + (2 if tier >= 3 else 0)
				if tier == 0:
					for i in n:
						_marks.append(0.12 + 0.76 * float(i) / float(n - 1))
				else:   # 0.71: uneven gaps, none under two-thirds of an even one's
					var gaps := []
					var sum := 0.0
					for i in n - 1:
						gaps.append(rng.randf_range(0.65, 1.35))
						sum += float(gaps[-1])
					var x := 0.12
					_marks.append(x)
					for g in gaps:
						x += 0.76 * float(g) / sum
						_marks.append(x)
				var even: float = 0.76 / float(n - 1)
				_reach = []
				for i in n:   # half the gap between marks (0.71: uneven, the nearer gap's share of it)
					var gap := even
					if tier > 0 and i > 0:
						gap = minf(gap, float(_marks[i]) - float(_marks[i - 1]))
					if tier > 0 and i < n - 1:
						gap = minf(gap, float(_marks[i + 1]) - float(_marks[i]))
					_reach.append(0.5 / float(n) * (gap / even if tier > 0 else 1.0))
				_new_pass()
			"pick":
				_cells = []
				_cols = PICK_COLS + (1 if tier >= 2 else 0)
				_pick_time = PICK_SECONDS + (1.0 if tier >= 2 else 0.0)
				var good := 0
				for i in _cols * _cols:
					var g: bool = rng.randf() < 0.5
					good += 1 if g else 0
					_cells.append([g, false, 6, 0.0, false])
				if good < 4:  # always something to find
					for i in 4:
						_cells[i * 5][0] = true
				if tier >= 1:   # 0.71: half the bad bushes show only one or two spotted berries
					for c in _cells:
						if not bool(c[0]) and rng.randf() < 0.5:
							c[2] = rng.randi_range(1, 2)
				if tier >= 3:   # 0.71: three good bushes still green, ripening as you watch
					var goods := []
					for i in _cells.size():
						if bool(_cells[i][0]):
							goods.append(i)
					for k in mini(3, goods.size() - 1):
						var j: int = goods.pop_at(rng.randi_range(0, goods.size() - 1))
						_cells[j][3] = rng.randf_range(2.0, 5.5)
				_left = _pick_time
			"pairs":
				var kinds := []
				for k in int(PAIR_KINDS[tier]):
					kinds.append_array([k, k])
				for i in range(kinds.size() - 1, 0, -1):
					var j := rng.randi_range(0, i)
					var tmp: int = kinds[i]
					kinds[i] = kinds[j]
					kinds[j] = tmp
				var seen := {}
				_cards = []
				for k in kinds:   # tier 3: the second of a kind is the ailment, the first its remedy
					_cards.append([k, 0, 1 if tier >= 3 and seen.has(k) else 0])
					seen[k] = true
				_pair_cols = [4, 5, 4, 4][tier]
				_pair_rows = [2, 2, 3, 3][tier]
				_pair_time = float(PAIR_TIME[tier])
				_up = []
				_turn_back = 0.0
				_left = _pair_time
			"follow":
				_trail_no = 0
				_fgrid = 5 if tier >= 2 else 4
				_new_trail()
			"guard":
				_blow = 0
				_new_blow()
			"talk":
				_gap_len = float(TALK_GAP[tier])
				_lines = []
				var breaths := []
				for i in TALK_LINES:
					breaths.append(false)
				var left: int = int(TALK_BREATHS[tier])
				while left > 0:   # which lines have a breath in them: exactly so many
					var k := rng.randi_range(0, TALK_LINES - 1)
					if not bool(breaths[k]):
						breaths[k] = true
						left -= 1
				for i in TALK_LINES:
					var talk := rng.randf_range(1.3, 2.3)
					_lines.append([talk, talk * rng.randf_range(0.35, 0.65) if bool(breaths[i]) else -1.0, rng.randi_range(0, 2)])
				_line = 0
				_new_line()
		queue_redraw()

	func stop() -> void:
		playing = false

	func _end(score: float) -> void:
		playing = false
		queue_redraw()
		finished.emit(clampf(score, 0.0, 1.0))

	func _mean() -> float:
		return _sum() / float(maxi(1, _scores.size()))

	func _sum() -> float:
		var total := 0.0
		for s in _scores:
			total += float(s)
		return total

	## 1.5 (bad_spot_ends): the spot to leave was hit: the game ends there, its score what was done so
	## far (`done`) out of the `whole` game's rounds.
	func _bad_spot(done: float, whole: int) -> void:
		bad_spot = true
		_flash = 0.25
		_end(done / float(maxi(1, whole)))

	func _process(delta: float) -> void:
		if playing and is_visible_in_tree():
			step(delta)

	## The game's clock: `delta` seconds pass (the check drives this directly).
	func step(delta: float) -> void:
		if not playing or waiting:
			return
		_t += delta
		_flash = maxf(0.0, _flash - delta)
		match game:
			"sigil":
				_left -= delta
				if _left <= 0.0:
					_sign_over(false)
			"stack":
				var v := _speed
				if tier >= 1:   # 0.71: the beam swings on its rope, its pace coming and going
					v *= 1.0 + 0.55 * sin(_t * 2.6 + float(_widths.size()))
				if tier >= 3:   # 0.71: the wind sways the wall
					_sway = 0.07 * sin(_t * 1.9)
				_beam_x += _dir * v * delta
				if _beam_x <= 0.0:
					_beam_x = 0.0
					_dir = 1.0
				elif _beam_x + _beam_w >= 1.0:
					_beam_x = 1.0 - _beam_w
					_dir = -1.0
			"strike":
				if _pause > 0.0:
					_pause -= delta
					if _pause <= 0.0:
						_round += 1
						if _round >= int(opts.get("rounds", 5)):
							_end(_mean())
						else:
							_new_strike()
				else:
					_mark += _dir * _speed * delta
					if _mark >= 1.0:
						_mark = 1.0
						_dir = -1.0
					elif _mark <= 0.0:
						_mark = 0.0
						_dir = 1.0
					var moving: bool = bool(opts.get("moving", false))
					if moving or tier >= 3:
						# 0.71: from tier 3 every zone drifts (ranged's, always drifting, faster)
						var drift: float = 0.18 if tier < 3 else (0.3 if moving else 0.14)
						_zone += _zone_dir * drift * delta
						if _zone > 0.85 or _zone < 0.15:
							_zone_dir = -_zone_dir
						if _zone2 >= 0.0:
							_zone2 += _zone2_dir * drift * delta
							if _zone2 > 0.85 or _zone2 < 0.15:
								_zone2_dir = -_zone2_dir
								_zone2 = clampf(_zone2, 0.15, 0.85)
						if _decoy >= 0.0:
							_decoy += _decoy_dir * drift * delta
							if _decoy > 0.85 or _decoy < 0.15:
								_decoy_dir = -_decoy_dir
								_decoy = clampf(_decoy, 0.15, 0.85)
						_keep_apart()
			"beat", "grow":
				# 0.71: at tier 3 the hand's pace wanders
				_mark += _speed * delta * ((1.0 + 0.35 * sin(_t * 3.1)) if tier >= 3 else 1.0)
				if _mark >= 1.0:
					_pass_over()
			"pick":
				_left -= delta
				if _left <= 0.0 or _all_good_found():
					_pick_over()
			"pairs":
				_left -= delta
				if _turn_back > 0.0:
					_turn_back -= delta
					if _turn_back <= 0.0:
						for i in _up:
							if int(_cards[i][1]) == 1:
								_cards[i][1] = 0
						_up = []
				if _left <= 0.0:
					_pairs_over()
			"follow":
				if _showing:
					_shown += delta
					if _shown >= STEP_SECONDS * (_trail.size() + 1):
						_showing = false
			"guard":
				if _pause > 0.0:
					_pause -= delta
					if _pause <= 0.0:
						_blow += 1
						if _blow >= BLOWS:
							_end(_mean())
						else:
							_new_blow()
				elif _feint_left > 0.0:   # 0.71: a feint holds the blow back a moment
					_feint_left -= delta
				else:
					_blow_left -= delta
					if _blow_left <= 0.0:
						_guard(-1)
			"talk":
				if _pause > 0.0:
					_pause -= delta
					if _pause <= 0.0:
						_line += 1
						if _line >= TALK_LINES:
							_end(_mean())
						else:
							_new_line()
				elif _your_turn:
					_gap -= delta
					if _gap <= 0.0:   # left too long: it goes quiet
						_said(-3, 0.0)
				elif _breathing > 0.0:
					_breathing = maxf(0.0, _breathing - delta)
				else:
					_spoken += delta * float(TALK_PACE[tier])
					var l: Array = _lines[_line]
					if not _breathed and float(l[1]) >= 0.0 and _spoken >= float(l[1]):
						_breathed = true
						_breathing = TALK_BREATH
					elif _spoken >= float(l[0]):
						_your_turn = true
						_gap = _gap_len
		queue_redraw()

	# --- the sign ---------------------------------------------------------------------------

	## Nine points in a square in the middle of the board (0.71: sixteen from tier 2).
	func _point(i: int) -> Vector2:
		var side: float = minf(size.x, size.y) * 0.72
		var origin := (size - Vector2(side, side)) * 0.5
		return origin + Vector2(i % _grid, i / _grid) * (side / float(_grid - 1))

	## A sign of five to seven points (0.71: more a tier): each step goes to a point not yet
	## used, never jumping over an unused one (as a phone's pattern lock won't). At tier 3 a
	## sign of eight or more is two strokes: the second begins at any point not yet used.
	func _new_sign() -> void:
		var want := 5 + int(SIGN_LONGER[tier]) + mini(_sign_no, 2)
		var cut := -1
		if tier >= 3 and want >= 8:
			cut = rng.randi_range(3, want - 3)
		for attempt in 40:
			var path := [rng.randi_range(0, _grid * _grid - 1)]
			while path.size() < want:
				var options := []
				for j in _grid * _grid:
					if j in path:
						continue
					if path.size() == cut or not _passes_unused(int(path[-1]), j, path):
						options.append(j)
				if options.is_empty():
					break
				path.append(options[rng.randi_range(0, options.size() - 1)])
			if path.size() == want:
				_sign = path
				break
		_breaks = [cut] if cut > 0 and _sign.size() == want else []
		_reached = 0
		_drawing = false
		_left = _sign_time

	## Whether a stroke from point a to point b passes over, or within a finger's reach of, a
	## point not yet in `path` (0.71: on the 4 x 4 field a slanting stroke can brush a stone
	## beside it, and touching a wrong stone breaks the stroke; on the 3 x 3 the reach is narrower,
	## so this is the old rule: never jump an unused point).
	func _passes_unused(a: int, b: int, path: Array) -> bool:
		var pa := Vector2(a % _grid, a / _grid)
		var pb := Vector2(b % _grid, b / _grid)
		var clear: float = _reach_frac() + 0.1   # in steps between points
		for j in _grid * _grid:
			if j == a or j == b or j in path:
				continue
			var q := Vector2(j % _grid, j / _grid)
			if Geometry2D.get_closest_point_to_segment(q, pa, pb).distance_to(q) < clear:
				return true
		return false

	## A finger's reach as a share of the step between points (3 x 3: 0.31; 4 x 4: 0.45).
	func _reach_frac() -> float:
		return minf(0.11 / (0.72 / float(_grid - 1)), 0.45)

	## Where the stroke now being drawn began (a lifted or broken stroke goes back to it).
	func _stroke_start() -> int:
		var at := 0
		for b in _breaks:
			if int(b) <= _reached and int(b) > at:
				at = int(b)
		return at

	func _sign_over(done: bool) -> void:
		var part: float = float(_reached) / float(maxi(1, _sign.size()))
		_scores.append((0.65 + 0.35 * clampf(_left / _sign_time, 0.0, 1.0)) if done else part * 0.6)
		_sign_no += 1
		if _sign_no >= SIGNS:
			_end(_mean())
		else:
			_new_sign()

	# --- the wall ---------------------------------------------------------------------------

	func _next_beam() -> void:
		var top: Array = _widths[-1]
		_beam_w = float(top[1])
		_beam_x = 0.0 if rng.randf() < 0.5 else 1.0 - _beam_w
		_dir = 1.0 if _beam_x == 0.0 else -1.0
		_speed = 0.55 + 0.12 * float(_widths.size())

	func _set_down() -> void:
		var top: Array = _widths[-1]
		var left: float = maxf(_beam_x, float(top[0]) + _sway)
		var right: float = minf(_beam_x + _beam_w, float(top[0]) + _sway + float(top[1]))
		if right - left <= 0.01:
			_wall_over()
			return
		_widths.append([left - _sway, right - left])   # (0.71: kept in the wall's own frame)
		if _widths.size() > _courses:
			_wall_over()
		else:
			_next_beam()

	func _wall_over() -> void:
		# 1.1 (wall_height_score; the designer: "Raise the wall should reward how high you get not total
		# volume, if the player manages to stack some thin ones that should be rewarded"): each course laid
		# is worth the same, however narrow; courses never laid are worth nothing. (It was each course's
		# width kept, so a tall wall of thin beams scored less than a short wide one.)
		_end(float(mini(_widths.size() - 1, _courses)) / float(_courses))

	# --- the strike -------------------------------------------------------------------------

	func _new_strike() -> void:
		var rounds := int(opts.get("rounds", 5))
		_zone_w = lerpf(0.24, 0.11, float(_round) / float(maxi(1, rounds - 1)))
		_zone = rng.randf_range(0.2, 0.8)
		_zone_dir = 1.0 if rng.randf() < 0.5 else -1.0
		_mark = 0.0 if rng.randf() < 0.5 else 1.0
		_dir = 1.0 if _mark == 0.0 else -1.0
		_speed = 0.75 + 0.1 * float(_round)
		_last_hit = -1.0
		_pause = 0.0
		# 0.71: a second zone (tier 2+) and a spot to leave (tier 1+), each clear of the others
		_zone2 = -1.0
		_decoy = -1.0
		_struck = [false, false]
		_hits = []
		if tier >= 2:
			_zone2 = _apart([_zone])
			_zone2_dir = 1.0 if rng.randf() < 0.5 else -1.0
		if tier >= 1:
			_decoy = _apart([_zone] + ([_zone2] if _zone2 >= 0.0 else []))
			_decoy_dir = 1.0 if rng.randf() < 0.5 else -1.0

	## 0.71: drifting zones and the spot to leave turn away from each other before they touch,
	## so each stays readable.
	func _keep_apart() -> void:
		var near := _zone_w * 1.15
		if _zone2 >= 0.0 and absf(_zone - _zone2) < near:
			_zone_dir = signf(_zone - _zone2) if _zone != _zone2 else 1.0
			_zone2_dir = -_zone_dir
		if _decoy >= 0.0:
			for z in _zone_centres():
				if absf(_decoy - float(z)) < near:
					_decoy_dir = signf(_decoy - float(z)) if _decoy != float(z) else 1.0

	## A place on the bar a zone's width and more from every one of `taken` (the best of a few tries).
	func _apart(taken: Array) -> float:
		var best := 0.5
		var best_d := -1.0
		for attempt in 30:
			var x := rng.randf_range(0.15, 0.85)
			var d := 1.0
			for t in taken:
				d = minf(d, absf(x - float(t)))
			if d > best_d:
				best = x
				best_d = d
			if d >= _zone_w + 0.06:
				break
		return best

	## The zones still to strike this blow: [centre, index].
	func _open_zones() -> Array:
		var out := []
		if not bool(_struck[0]):
			out.append([_zone, 0])
		if _zone2 >= 0.0 and not bool(_struck[1]):
			out.append([_zone2, 1])
		return out

	func _strike() -> void:
		var near: Array = [_zone, 0]
		for z in _open_zones():
			if absf(_mark - float(z[0])) < absf(_mark - float(near[0])) or bool(_struck[int(near[1])]):
				near = z
		var off: float = absf(_mark - float(near[0]))
		var half: float = _zone_w * 0.5
		var on_decoy: bool = off > half and _decoy >= 0.0 and absf(_mark - _decoy) <= half
		if on_decoy:   # 1.5 (bad_spot_ends)
			_last_hit = _mark
			_hits.append(_mark)
			_bad_spot(_sum(), int(opts.get("rounds", 5)) * (2 if _zone2 >= 0.0 else 1))
			return
		# In the zone: all of it, a little more for dead centre. Outside: something for a near miss
		# Each tap takes the nearest zone still to strike.
		_scores.append((0.8 + 0.2 * (1.0 - off / half)) if off <= half else maxf(0.0, 0.5 - (off - half) / 0.2))
		_struck[int(near[1])] = true
		_last_hit = _mark
		if _scene() == "range" and off <= half:   # 1.1: it stays in the target
			var k: int = _stuck[int(near[1])].size()
			_stuck[int(near[1])].append([clampf((_mark - float(near[0])) / maxf(0.001, half), -0.85, 0.85), float((k * 5 + 2) % 7 - 3) / 6.0])
		else:
			_hits.append(_mark)
		_flash = 0.0 if off <= half else 0.2
		if _open_zones().is_empty():
			_pause = 0.45

	# --- the beat ---------------------------------------------------------------------------

	func _new_pass() -> void:
		_mark = 0.0
		_speed = 0.28 + 0.07 * float(_pass)
		_taps = []
		_hit = []
		_rests = []
		for m in _marks:
			_hit.append(-1.0)
			_rests.append(false)
		if tier >= 2:   # 0.71: marks to leave this pass, never the first (one at tier 2, two at 3)
			var free := range(1, _marks.size())
			for k in (2 if tier >= 3 else 1):
				_rests[free.pop_at(rng.randi_range(0, free.size() - 1))] = true

	## The marks to tap this pass (all but the rests).
	func _to_tap() -> int:
		return _rests.count(false)

	func _beat() -> void:
		_taps.append(_mark)
		var best := -1
		var best_d := 1e9
		for i in _marks.size():
			var d: float = absf(float(_marks[i]) - _mark)
			if float(_hit[i]) < 0.0 and d < best_d:
				best = i
				best_d = d
		var reach: float = float(_reach[best]) if best >= 0 else 0.0   # half the gap between marks
		if best >= 0 and best_d <= reach and bool(_rests[best]):
			_hit[best] = 0.0   # 0.71: a seed on a stone, a squeeze at a knocked pail; 1.5 (bad_spot_ends): it ends there
			_taps.pop_back()
			_bad_spot(_sum() + _pass_score(), int(opts.get("passes", 2)))
		elif best >= 0 and best_d <= reach:
			_hit[best] = 1.0 - 0.6 * best_d / reach
			if game == "grow":
				_shoots.append([best, float(_hit[best]), _t])
		else:
			_flash = 0.15   # a seed wasted between marks

	## What this pass has scored so far: its marks hit, less a little for each seed wasted.
	func _pass_score() -> float:
		var total := 0.0
		for i in _hit.size():
			if not bool(_rests[i]):
				total += maxf(0.0, float(_hit[i]))
		var real := _to_tap()
		return maxf(0.0, total / float(real) - 0.08 * maxi(0, _taps.size() - real))

	func _pass_over() -> void:
		_scores.append(_pass_score())
		_pass += 1
		if _pass >= int(opts.get("passes", 2)):
			_end(_mean())
		else:
			_new_pass()

	# --- the pick ---------------------------------------------------------------------------

	func _cell_rect(i: int, cols: int, rows: int) -> Rect2:
		var pad := 10.0
		var w: float = (size.x - pad * (cols + 1)) / cols
		var h: float = (size.y - 30.0 - pad * (rows + 1)) / rows
		return Rect2(pad + (i % cols) * (w + pad), 24.0 + pad + (i / cols) * (h + pad), w, h)

	func _cell_at(p: Vector2, cols: int, rows: int) -> int:
		for i in cols * rows:
			if _cell_rect(i, cols, rows).has_point(p):
				return i
		return -1

	func _all_good_found() -> bool:
		for c in _cells:
			if bool(c[0]) and not bool(c[1]):
				return false
		return true

	## 0.71: a good bush still green (tier 3): not to be picked yet.
	func _green(c: Array) -> bool:
		return _t < float(c[3])

	func _pick(i: int) -> void:
		if i < 0 or bool(_cells[i][1]):
			return
		_cells[i][1] = true
		if bool(_cells[i][0]) and _green(_cells[i]):
			_cells[i][4] = true   # picked green: spoilt, and wrong
		if not bool(_cells[i][0]) or bool(_cells[i][4]):
			_bad_spot(_found(), 1)   # 1.5 (bad_spot_ends)

	## How much of the good fruit has been found, 0..1.
	func _found() -> float:
		var good := 0
		var found := 0
		for c in _cells:
			if bool(c[0]):
				good += 1
				found += 1 if bool(c[1]) and not bool(c[4]) else 0
		return float(found) / float(maxi(1, good))

	func _pick_over() -> void:
		_end(_found())

	# --- the pairs --------------------------------------------------------------------------

	func _turn(i: int) -> void:
		if _turn_back > 0.0 or int(_cards[i][1]) != 0:
			return
		_cards[i][1] = 1
		_up.append(i)
		if _up.size() == 2:
			if int(_cards[_up[0]][0]) == int(_cards[_up[1]][0]):
				_cards[_up[0]][1] = 2
				_cards[_up[1]][1] = 2
				_up = []
				if _cards.all(func(c): return int(c[1]) == 2):
					_pairs_over()
			else:
				_turn_back = 0.7

	func _pairs_over() -> void:
		var found := 0
		for c in _cards:
			found += 1 if int(c[1]) == 2 else 0
		var part: float = float(found) / float(_cards.size())
		_end(part * (0.65 + 0.35 * clampf(_left / _pair_time, 0.0, 1.0)) if found == _cards.size() else part * 0.65)

	# --- the trail --------------------------------------------------------------------------

	func _new_trail() -> void:
		var want := 5 + int(TRAIL_LONGER[tier]) + _trail_no
		var t := _walk(want, [])
		if not t.is_empty():
			_trail = t
		_deer = _walk(_trail.size(), _trail) if tier >= 3 else []   # 0.71: a deer's, off the trail
		_shown = 0.0
		_showing = true
		_stepped = 0

	## A walk of `want` tiles, each beside the last (0.71: corners cut from tier 2), none twice
	## and none in `avoid`; [] if none was found.
	func _walk(want: int, avoid: Array) -> Array:
		var g := _fgrid
		var dirs := [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]
		if tier >= 2:
			dirs += [Vector2i(1, 1), Vector2i(-1, 1), Vector2i(1, -1), Vector2i(-1, -1)]
		for attempt in 40:
			var path := [rng.randi_range(0, g * g - 1)]
			if path[0] in avoid:
				continue
			while path.size() < want:
				var options := []
				var at := Vector2i(int(path[-1]) % g, int(path[-1]) / g)
				for d in dirs:
					var q: Vector2i = at + d
					if q.x >= 0 and q.y >= 0 and q.x < g and q.y < g and not (q.y * g + q.x) in path and not (q.y * g + q.x) in avoid:
						options.append(q.y * g + q.x)
				if options.is_empty():
					break
				path.append(options[rng.randi_range(0, options.size() - 1)])
			if path.size() == want:
				return path
		return []

	## 0.91.1 (playtest: "Follow the trail minigame - highlight the starting square"): the tile the
	## trail begins on, lit while it's your turn and you haven't stepped on it yet; -1 otherwise.
	func trail_start() -> int:
		if game != "follow" or not playing or _showing or _stepped > 0 or _trail.is_empty():
			return -1
		return int(_trail[0])

	func _step(i: int) -> void:
		if _showing or i < 0:
			return
		if i == int(_trail[_stepped]):
			_stepped += 1
			if _stepped == _trail.size():
				_trail_over()
		elif i in _deer:   # 1.5 (bad_spot_ends)
			_bad_spot(_sum() + float(_stepped) / float(_trail.size()), TRAILS)
		else:
			_flash = 0.25
			_trail_over()

	func _trail_over() -> void:
		_scores.append(float(_stepped) / float(_trail.size()))
		_trail_no += 1
		if _trail_no >= TRAILS:
			_end(_mean())
		else:
			_new_trail()

	# --- the guard --------------------------------------------------------------------------

	func _new_blow() -> void:
		_side = rng.randi_range(0, 3)
		_blow_time = lerpf(1.1, 0.6, float(_blow) / float(BLOWS - 1))
		_blow_left = _blow_time
		_guarded = -1
		_pause = 0.0
		# 0.71: one blow in a few is a thrust (tier 3), from two sides (tier 2+), or feinted (tier 1+)
		_side2 = -1
		_feint = -1
		_feint_left = 0.0
		_got = []
		if tier >= 1:
			var r := rng.randf()
			if tier >= 3 and r < 0.2:
				_side = THRUST
			elif tier >= 2 and r < (0.45 if tier >= 3 else 0.3):
				_side2 = (_side + rng.randi_range(1, 3)) % 4
				_blow_time *= 1.4   # two taps to make
				_blow_left = _blow_time
			elif r < (0.7 if tier >= 3 else (0.6 if tier >= 2 else 0.4)):
				_feint = (_side + rng.randi_range(1, 3)) % 4
				_feint_left = FEINT_SECONDS

	## Which side of the board a point is on: 0 up, 1 right, 2 down, 3 left (the four
	## triangles the diagonals cut it into).
	func _side_at(p: Vector2) -> int:
		if tier >= 3 and p.distance_to(size * 0.5) <= SHIELD_REACH:
			return THRUST   # 0.71: the shield, for a thrust
		var v := (p - size * 0.5) / size
		if absf(v.x) > absf(v.y):
			return 1 if v.x > 0.0 else 3
		return 2 if v.y > 0.0 else 0

	func _guard(side: int) -> void:
		if _feint_left > 0.0 and side == _feint:   # 1.5 (bad_spot_ends)
			_guarded = side
			_bad_spot(_sum(), BLOWS)
			return
		var need := [_side] + ([_side2] if _side2 >= 0 else [])
		var good: bool = side in need and not side in _got
		_guarded = side
		if good:
			_got.append(side)
			if _got.size() < need.size():
				return   # 0.71: one side of two guarded; the other still to come
		# Every side guarded: by how much time was left. A wrong side, or too late: nothing
		# (0.71: half of what a two-sided blow had guarded).
		_scores.append((0.7 + 0.3 * clampf(_blow_left / _blow_time, 0.0, 1.0)) if good else 0.5 * float(_got.size()) / float(need.size()))
		_feint_left = 0.0
		_flash = 0.0 if good else 0.2
		_pause = 0.35

	# --- the talk (1.1) ------------------------------------------------------------------------

	func _new_line() -> void:
		_spoken = 0.0
		_breathing = 0.0
		_breathed = false
		_your_turn = false
		_gap = 0.0
		_answer = -2
		_pause = 0.0

	## The face they wear this line: 0 glad, 1 low, 2 cross.
	func mood() -> int:
		return int(_lines[_line][2]) if _line < _lines.size() else 0

	## The reply that fits their face (tier 2+; below it any answer fits).
	func fitting_reply() -> int:
		return mood()

	## An answer: `r` the reply tapped (0..2), or -1 for a tap anywhere (below tier 2). On their turn
	## it cuts in (nothing for the line); on yours, by how soon (full marks within TALK_GRACE, then
	## less, to 0.6 at the last moment) and, from tier 2, whether it fits their face.
	func _reply(r: int) -> void:
		if not playing or _pause > 0.0:
			return
		if not _your_turn:
			_said(-1, 0.0)
			return
		var waited := _gap_len - _gap
		var q := 1.0 if waited <= TALK_GRACE else lerpf(1.0, 0.6, clampf((waited - TALK_GRACE) / maxf(0.01, _gap_len - TALK_GRACE), 0.0, 1.0))
		if tier >= 2 and r != fitting_reply():
			q = TALK_WRONG
		_said(r if r >= 0 else fitting_reply(), q)

	func _said(what: int, q: float) -> void:
		_answer = what
		_answer_q = q
		_scores.append(q)
		_your_turn = false
		_gap = 0.0
		_flash = 0.2 if q <= 0.0 else 0.0
		_pause = TALK_SAID

	## Where the three replies sit, along the bottom (tier 2+).
	func reply_rect(i: int) -> Rect2:
		var pad := 10.0
		var w := (size.x - pad * 4.0) / 3.0
		return Rect2(pad + float(i) * (w + pad), size.y - 78.0, w, 58.0)

	func _reply_at(p: Vector2) -> int:
		for i in 3:
			if reply_rect(i).grow(4.0).has_point(p):
				return i
		return -2

	# --- input --------------------------------------------------------------------------------

	func _gui_input(event: InputEvent) -> void:
		if not playing:
			return
		var down: bool = event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed
		if waiting:   # 0.99.1: the tap that starts it is only that
			if down:
				waiting = false
				accept_event()
				queue_redraw()
			return
		match game:
			"stack":
				if down:
					_set_down()
					accept_event()
			"strike":
				if down and _pause <= 0.0:
					_strike()
					accept_event()
			"beat", "grow":
				if down:
					_beat()
					accept_event()
			"pick":
				if down:
					_pick(_cell_at(event.position, _cols, _cols))
					accept_event()
			"pairs":
				if down:
					var i := _cell_at(event.position, _pair_cols, _pair_rows)
					if i >= 0:
						_turn(i)
					accept_event()
			"follow":
				if down:
					_step(_cell_at(event.position, _fgrid, _fgrid))
					accept_event()
			"guard":
				if down and _pause <= 0.0:
					_guard(_side_at(event.position))
					accept_event()
			"talk":
				if down and _pause <= 0.0:
					var r := -1 if tier < 2 else _reply_at(event.position)
					if r >= -1:   # (from tier 2 only a reply is an answer: a tap elsewhere is nothing)
						_reply(r)
					accept_event()
			"sigil":
				_sign_input(event)

	## 0.71: whether the stroke now drawn is done and the next must be begun afresh (tier 3).
	func _at_break() -> bool:
		return _reached in _breaks

	func _sign_input(event: InputEvent) -> void:
		if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
			if event.pressed:
				_finger = event.position
				if _near(event.position) == int(_sign[0]) and _reached == 0:
					_drawing = true
					_reached = 1
				elif _at_break() and _near(event.position) == int(_sign[_reached]):
					_drawing = true   # 0.71: the next stroke begun at its own point
					_reached += 1
			elif _drawing:
				_drawing = false
				if _reached < _sign.size() and not _at_break():
					_reached = _stroke_start()   # lifted: begin the stroke again (the time runs on)
					_flash = 0.25
			accept_event()
		elif event is InputEventMouseMotion and _drawing:
			_finger = event.position
			var at := _near(event.position)
			if at >= 0 and _reached < _sign.size():
				if at == int(_sign[_reached]):
					_reached += 1
					if _reached == _sign.size():
						_drawing = false
						_sign_over(true)
					elif _at_break():
						_drawing = false   # 0.71: this stroke is done; lift, and begin the next
				elif not at in _sign.slice(0, _reached):
					_reached = _stroke_start()   # a wrong point: the stroke is broken
					_drawing = false
					_flash = 0.25
			accept_event()

	## 0.71: how near a finger must come to a point (never so far it could reach two).
	func _reach_px() -> float:
		return minf(size.x, size.y) * 0.72 / float(_grid - 1) * _reach_frac()

	func _near(p: Vector2) -> int:
		var reach: float = _reach_px()
		for i in _grid * _grid:
			if _point(i).distance_to(p) <= reach:
				return i
		return -1

	# --- drawing ------------------------------------------------------------------------------
	# 0.30 (playtest: "a bit bland and blocky... make them on-theme"). Each game is drawn as the
	# thing it is: a night sky for the sign, logs for the wall, the forge, the pot, the bench
	# and the butts for the four strikes, a furrow and a milking rail for the beats, a
	# thicket, a healer's table, a forest floor, a shield. Only the drawing changed: where
	# things are and what a tap does are as before.

	const INK := Color("3a2718")
	# Nine runes, one a stone, as line segments in a 12-pixel box about the stone's centre
	# (after the old futhark's shapes: fehu, uruz, thurisaz, ansuz, raido, kaunan, gebo, wunjo, hagalaz).
	const RUNES := [
		[[-3, -6, -3, 6], [-3, -2, 4, -6], [-3, 2, 4, -2]],
		[[-4, -6, -4, 6], [-4, -6, 4, -2], [4, -2, 4, 6]],
		[[-3, -6, -3, 6], [-3, -3, 3, 0], [3, 0, -3, 3]],
		[[-3, -6, -3, 6], [-3, -6, 3, -3], [-3, -1, 3, 2]],
		[[-4, -6, -4, 6], [-4, -6, 3, -3], [3, -3, -4, 0], [-4, 0, 4, 6]],
		[[4, -6, -3, 0], [-3, 0, 4, 6]],
		[[-5, -6, 5, 6], [5, -6, -5, 6]],
		[[-3, -6, -3, 6], [-3, -6, 3, -3], [3, -3, -3, 0]],
		[[-4, -6, -4, 6], [4, -6, 4, 6], [-4, -2, 4, 2]],
	]

	static func _h(i: int, salt: int) -> int:
		var h := ((i * 73856093) ^ (salt * 19349663)) & 0x7fffffff
		return ((h ^ (h >> 13)) * 1274126177) & 0x7fffffff

	func _scene() -> String:
		return String(opts.get("scene", ""))

	func _draw() -> void:
		_backdrop()
		match game:
			"sigil":
				_draw_sign()
			"stack":
				_draw_wall()
			"strike":
				_draw_strike()
			"beat":
				_draw_beat()
			"grow":
				_draw_grow()
			"pick":
				_draw_pick()
			"pairs":
				_draw_pairs()
			"follow":
				_draw_trail()
			"guard":
				_draw_guard()
			"talk":
				_draw_talk()
		if _flash > 0.0:
			draw_rect(Rect2(Vector2.ZERO, size), Color(Palette.DANGER, 0.14))
		if waiting and playing:   # 0.99.1: "Tap to start" over the board, the words above it read first
			draw_rect(Rect2(Vector2.ZERO, size), Color(0, 0, 0, 0.35))
			var f: Font = get_theme_default_font()
			var fs := UI.px(22)
			var words := "Tap to start"
			var w := f.get_string_size(words, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
			var band := Rect2(Vector2(size.x * 0.5 - w * 0.5 - 18.0, size.y * 0.5 - fs * 0.9), Vector2(w + 36.0, fs * 1.8))
			draw_rect(band, Palette.PANEL)
			draw_rect(band, Palette.BUTTON_BORDER, false, 2.0)
			draw_string(f, Vector2(size.x * 0.5 - w * 0.5, size.y * 0.5 + fs * 0.35), words, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Palette.TEXT)

	func _bands(top: Color, bottom: Color, from := 0.0, to := 1.0, n := 8) -> void:
		for b in n:
			var y0: float = size.y * lerpf(from, to, float(b) / n)
			draw_rect(Rect2(0, y0, size.x, size.y * (to - from) / n + 1.0), top.lerp(bottom, float(b) / float(n - 1)))

	func _tufts(count: int, salt: int, colour: Color, y_from := 0.0) -> void:
		for k in count:
			var h := _h(k, salt)
			var at := Vector2(float(h % 1000) / 1000.0 * size.x, y_from + float((h >> 10) % 1000) / 1000.0 * (size.y - y_from))
			draw_rect(Rect2(at, Vector2(2, 5)), colour)
			draw_rect(Rect2(at + Vector2(3, 2), Vector2(2, 3)), colour)
			draw_rect(Rect2(at + Vector2(-3, 3), Vector2(2, 2)), colour)

	func _flames(x0: float, x1: float, base_y: float, height: float, salt: int) -> void:
		var x := x0
		var k := 0
		while x < x1:
			var h := _h(k, salt)
			var lick: float = height * (0.55 + 0.45 * sin(_t * (5.0 + h % 4) + k))
			draw_rect(Rect2(x, base_y - lick, 6, lick), Color("e8743b"))
			draw_rect(Rect2(x + 1, base_y - lick * 0.65, 4, lick * 0.65), Color("f2b33d"))
			draw_rect(Rect2(x + 2, base_y - lick * 0.3, 2, lick * 0.3), Color("fff0a8"))
			x += 8.0
			k += 1

	func _backdrop() -> void:
		var full := Rect2(Vector2.ZERO, size)
		match game:
			"sigil":
				if _scene() == "parchment":
					_parchment()
					return
				_bands(Color("17203a"), Color("2c3a63"))
				for k in 46:
					var h := _h(k, 3)
					var a: float = 0.35 + 0.65 * absf(sin(_t * (0.6 + (h % 7) * 0.2) + k))
					draw_rect(Rect2(float(h % 997) / 997.0 * size.x, float((h >> 9) % 991) / 991.0 * size.y, 2, 2), Color(1, 1, 0.9, a * 0.8))
			"stack":
				_bands(Color("a8d8ee"), Color("e6f3e2"), 0.0, 0.85)
				var x := 0.0
				while x < size.x:
					var y: float = size.y * 0.74 + sin(x * 0.02) * 9.0
					draw_rect(Rect2(x, floorf(y / 2.0) * 2.0, 4, size.y - y), Color("9cc46a"))
					x += 4.0
			"pick", "follow":
				draw_rect(full, Color("7fae52"))
				for k in 14:
					var h := _h(k, 7)
					draw_rect(Rect2(float(h % 900) / 900.0 * size.x, float((h >> 9) % 900) / 900.0 * size.y, 26 + h % 30, 10 + (h >> 4) % 12), Color("76a44b"))
				_tufts(26, 11, Color("5f8f3d"))
			"pairs":
				draw_rect(full, Color("b98a55"))
				var y := 0.0
				var row := 0
				while y < size.y:
					draw_rect(Rect2(0, y, size.x, 2), Color("8a6238"))
					for k in 3:
						var h := _h(row * 5 + k, 13)
						draw_rect(Rect2(float(h % 800) / 800.0 * size.x, y + 8 + (h >> 8) % 20, 30 + h % 40, 1), Color("a9794a"))
					y += 44.0
					row += 1
			"guard":
				draw_rect(full, Color("c4a574"))
				for k in 30:
					var h := _h(k, 17)
					draw_rect(Rect2(float(h % 900) / 900.0 * size.x, float((h >> 9) % 900) / 900.0 * size.y, 6 + h % 10, 2), Color("b39263"))
			"strike":
				match _scene():
					"forge":
						_bands(Color("2b2320"), Color("4a332a"))
						draw_rect(Rect2(0, size.y - 34.0, size.x, 34.0), Color("3a2a22"))
						_flames(10.0, size.x - 10.0, size.y - 6.0, 30.0, 5)
					"pot":
						_bands(Color("6b5240"), Color("8a6a4c"))
						for k in 5:   # the hearth's stones
							draw_rect(Rect2(8 + k * (size.x - 16) / 5.0, size.y - 30.0, (size.x - 16) / 5.0 - 4, 24), Color("77736b"))
						_flames(24.0, size.x - 24.0, size.y - 30.0, 26.0, 9)
					"range":
						_bands(Color("a8d8ee"), Color("e6f3e2"), 0.0, 0.62)
						draw_rect(Rect2(0, size.y * 0.62, size.x, size.y * 0.38), Color("8fb85a"))
						_tufts(16, 21, Color("6f9a44"), size.y * 0.66)
					_:
						draw_rect(full, Color("c9a26a"))   # the bench
						for k in 12:
							draw_rect(Rect2(0, 30 + k * 52, size.x, 2), Color("a9794a"))
				_dressing()
			"talk":   # 1.1: inside by the hearth: plank walls, a beaten floor, the fire's glow at one side
				_bands(Color("5a3f2c"), Color("6e4e36"), 0.0, 0.72)
				var x := 0.0
				var k := 0
				while x < size.x:   # the planks
					draw_rect(Rect2(x, 0, 2, size.y * 0.72), Color("47311f"))
					var h := _h(k, 61)
					draw_rect(Rect2(x + 6 + h % 20, (h >> 8) % int(maxf(1.0, size.y * 0.6)), 3, 3), Color("47311f"))
					x += 34.0
					k += 1
				draw_rect(Rect2(0, size.y * 0.72, size.x, size.y * 0.28), Color("8a6a48"))
				draw_rect(Rect2(0, size.y * 0.72, size.x, 4), Color("3b2a1d"))
				_tufts(14, 67, Color("a58258"), size.y * 0.76)
				var fire := Vector2(30.0, size.y * 0.72)
				var glow: float = 0.16 + 0.05 * sin(_t * 3.0)
				draw_circle(fire, 90.0, Color(1.0, 0.62, 0.25, glow * 0.6))
				draw_circle(fire, 50.0, Color(1.0, 0.7, 0.3, glow))
				for j in 4:   # the hearth's stones
					draw_rect(Rect2(fire.x - 30 + j * 16, fire.y - 10, 14, 12), Color("77736b"))
				_flames(fire.x - 22.0, fire.x + 26.0, fire.y - 10.0, 24.0, 69)
			"grow":   # 0.99: a meadow under an open sky, the oak alone in it (nothing made by hand)
				_bands(Color("9ccfe8"), Color("e2f0dc"), 0.0, 0.78)
				for k in 3:   # far hills
					var hx: float = size.x * (0.1 + 0.4 * k)
					draw_circle(Vector2(hx, size.y * 0.8), size.x * 0.22, Color("a9c98a").lerp(Color("cfe3bf"), 0.3 * k))
				draw_rect(Rect2(0, size.y * 0.78, size.x, size.y * 0.22), Color("7fae4e"))
				_tufts(20, 31, Color("679a3c"), size.y * 0.8)
			"beat":
				if _scene() == "milk":
					_bands(Color("8a6a4c"), Color("a58258"))
					draw_rect(Rect2(0, size.y - 40.0, size.x, 40.0), Color("d9c27a"))   # straw
					_tufts(18, 23, Color("c2a85c"), size.y - 38.0)
				else:
					_bands(Color("a8d8ee"), Color("e6f3e2"), 0.0, 0.3)
					draw_rect(Rect2(0, size.y * 0.3, size.x, size.y * 0.7), Color("8a5f3c"))
					var y := size.y * 0.3 + 10.0
					while y < size.y:   # the ploughed rows
						draw_rect(Rect2(0, y, size.x, 3), Color("75502f"))
						y += 16.0
				_dressing()

	## Draws what follows `k` times the size, about `pivot` (the props are drawn small).
	func _zoom(pivot: Vector2, k: float) -> void:
		draw_set_transform(pivot * (1.0 - k), 0.0, Vector2(k, k))

	func _unzoom() -> void:
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

	## What stands behind the bar in the strike and beat scenes.
	func _dressing() -> void:
		var w := size.x
		var bar := _bar()
		match _scene():
			"forge":   # the hearth: a brick arch, coals glowing in its mouth
				var hr := Rect2(w * 0.2, 44.0, w * 0.6, bar.position.y - 120.0)
				draw_rect(hr.grow(10.0), Color("5a4036"))
				var row := 0
				var y := hr.position.y - 10.0
				while y < hr.end.y + 10.0:
					draw_rect(Rect2(hr.position.x - 10.0, y, hr.size.x + 20.0, 2), Color("3b2a24"))
					var x := hr.position.x - 10.0 + (14.0 if row % 2 == 0 else 0.0)
					while x < hr.end.x + 10.0:
						draw_rect(Rect2(x, y, 2, 14), Color("3b2a24"))
						x += 28.0
					y += 14.0
					row += 1
				draw_rect(hr, Color("1c1513"))
				for k in 18:
					var h := _h(k, 41)
					var a: float = 0.55 + 0.45 * sin(_t * (2.0 + h % 3) + k)
					draw_rect(Rect2(hr.position.x + 6 + (h % int(hr.size.x - 22)), hr.end.y - 12 - (h >> 9) % 22, 10, 8), Color("e8743b").lerp(Color("ffd66b"), a))
				_flames(hr.position.x + 8.0, hr.end.x - 8.0, hr.end.y - 16.0, minf(60.0, hr.size.y * 0.5), 43)
			"pot":   # the hearth's arch of stones, a hook above the fire
				for k in 9:
					var a := PI * float(k) / 8.0
					var c := Vector2(w * 0.5 - cos(a) * w * 0.4, bar.position.y - 40.0 - sin(a) * 110.0)
					draw_rect(Rect2(c - Vector2(20, 14), Vector2(40, 28)), Color("77736b"))
					draw_rect(Rect2(c - Vector2(20, 14), Vector2(40, 5)), Color("8f8b82"))
					draw_rect(Rect2(c - Vector2(20, 14), Vector2(40, 28)), Color("4f4c46"), false, 2.0)
				draw_rect(Rect2(w * 0.5 - 2, bar.position.y - 150.0, 4, 70), Color("3c3c42"))
				_flames(bar.position.x + 10.0, bar.end.x - 10.0, bar.end.y + 34.0, 30.0, 47)
				draw_rect(Rect2(bar.position.x, bar.end.y + 30.0, bar.size.x, 8), Color("5e4026"))
			"range":   # trees along the far hedge
				for k in 6:
					var tx := w * (0.08 + 0.17 * k) + float(_h(k, 51) % 12)
					var ty := size.y * 0.62
					draw_rect(Rect2(tx - 3, ty - 26, 6, 28), Color("6b4a2e"))
					draw_rect(Rect2(tx - 20, ty - 60, 40, 30), Color("5d9e3e"))
					draw_rect(Rect2(tx - 14, ty - 72, 28, 14), Color("78b84a"))
					draw_rect(Rect2(tx - 24, ty - 48, 48, 12), Color("4c8a36"))
			"milk":   # the goat, patient for now
				var g := Vector2(w * 0.5, bar.position.y - 70.0)
				var bob: float = sin(_t * 2.0) * 1.5
				draw_rect(Rect2(g.x - 52, g.y - 20 + bob, 92, 44), Color("f4efe2"))
				draw_rect(Rect2(g.x - 52, g.y + 12 + bob, 92, 12), Color("d9d2c0"))
				draw_rect(Rect2(g.x + 30, g.y - 46 + bob, 36, 34), Color("f4efe2"))          # the head
				draw_rect(Rect2(g.x + 56, g.y - 30 + bob, 16, 14), Color("e3dccb"))
				draw_rect(Rect2(g.x + 52, g.y - 36 + bob, 4, 4), INK)
				draw_rect(Rect2(g.x + 34, g.y - 58 + bob, 5, 14), Color("8a6238"))            # horns
				draw_rect(Rect2(g.x + 46, g.y - 58 + bob, 5, 14), Color("8a6238"))
				draw_rect(Rect2(g.x + 60, g.y - 16 + bob, 4, 12), Color("d9d2c0"))            # a beard
				for lx in [-44.0, -24.0, 12.0, 30.0]:
					draw_rect(Rect2(g.x + lx, g.y + 24, 8, 32), Color("e3dccb"))
					draw_rect(Rect2(g.x + lx, g.y + 50, 8, 6), INK)
				draw_rect(Rect2(g.x - 60, g.y - 14 + bob, 10, 6), Color("f4efe2"))            # the tail
				draw_rect(Rect2(g.x - 14, g.y + 22 + bob, 18, 10), Color("f0c2b8"))           # the udder
			"furrow":
				draw_rect(Rect2(w * 0.74, size.y * 0.08, 26, 26), Color("fff3b0"))            # the sun
				for k in 5:   # a fence along the field's far edge
					draw_rect(Rect2(w * (0.06 + 0.22 * k), size.y * 0.3 - 26, 6, 28), Color("8a6238"))
				draw_rect(Rect2(0, size.y * 0.3 - 20, w, 4), Color("a9794a"))
				draw_rect(Rect2(0, size.y * 0.3 - 10, w, 4), Color("a9794a"))
			_:   # the bench: tools on the wall behind
				draw_rect(Rect2(0, 0, w, bar.position.y - 60.0), Color("a58258"))
				draw_rect(Rect2(0, bar.position.y - 62.0, w, 4), Color("75502f"))
				draw_rect(Rect2(w * 0.14, 50, 70, 8), Color("c9ccd4"))                         # a saw
				for k in 8:
					draw_rect(Rect2(w * 0.14 + k * 9, 58, 4, 4), Color("c9ccd4"))
				draw_rect(Rect2(w * 0.14 + 70, 44, 22, 20), Color("8a6238"))
				draw_rect(Rect2(w * 0.55, 40, 8, 56), Color("8a6238"))                         # a mallet
				draw_rect(Rect2(w * 0.55 - 14, 40, 36, 20), Color("b98a55"))
				draw_rect(Rect2(w * 0.8, 44, 6, 60), Color("55575f"))                          # a chisel
				draw_rect(Rect2(w * 0.8 - 3, 44, 12, 18), Color("8a6238"))

	func _caption(text: String) -> void:
		var dark: bool = game == "talk" or (game == "sigil" and _scene() != "parchment") or (game == "strike" and _scene() in ["forge", "pot"]) or (game == "beat" and _scene() == "milk")
		var w: float = UI.font(600).get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, UI.px(14)).x
		draw_rect(Rect2(2, 3, w + 10, 21), Color(0.1, 0.07, 0.04, 0.45) if dark else Color(Palette.PANEL, 0.85))
		draw_string(UI.font(600), Vector2(7, 19), text, HORIZONTAL_ALIGNMENT_LEFT, -1, UI.px(14), Palette.PANEL if dark else INK)

	func _time_bar(frac: float) -> void:
		draw_rect(Rect2(0, size.y - 8.0, size.x, 8.0), Color(INK, 0.55))
		draw_rect(Rect2(1, size.y - 7.0, (size.x - 2.0) * clampf(frac, 0.0, 1.0), 6.0), Palette.HEARTH)
		draw_rect(Rect2(1, size.y - 7.0, (size.x - 2.0) * clampf(frac, 0.0, 1.0), 2.0), Color("f2b33d"))

	# 0.69.1 (playtest: "Calligraphy minigame: needs its own background with an ink-brush / quill
	# feel, not runes on a night sky"): a sheet of parchment on the scribe's desk, ruled faintly,
	# its fibres and foxing, an inkwell with a quill standing in it; the strokes go down in ink.
	const PARCH := Color("f1e2bb")
	const PARCH_DARK := Color("dcc495")
	const INK_WET := Color("1c130b")
	const PENCIL := Color(0.45, 0.33, 0.2)

	## 0.99.1: a skin's outline round `r`: its sides wander in and out a few pixels, by the hash
	## (the same sheet every time), its corners a little rounded.
	func _parch_edge(r: Rect2) -> PackedVector2Array:
		var out := PackedVector2Array()
		var steps := 12
		var corners := [r.position, Vector2(r.end.x, r.position.y), r.end, Vector2(r.position.x, r.end.y)]
		for side in 4:
			var a: Vector2 = corners[side]
			var b: Vector2 = corners[(side + 1) % 4]
			var inward := (r.get_center() - a.lerp(b, 0.5)).normalized()
			for i in steps:
				var f := float(i) / steps
				var h := _h(side * 31 + i, 83)
				var wob := float(h % 7) - 1.0
				if i == 0:
					wob = 5.0   # the corner, worn round
				out.append(a.lerp(b, f) + inward * wob)
		return out

	func _parchment() -> void:
		_bands(Color("5e3b1f"), Color("4a2e18"))   # the desk
		var sheet := Rect2(Vector2(10, 10), size - Vector2(20, 20))
		# 0.99.1 (the designer, NPE notes: "The calligraphy paper in the minigame is ruled like a
		# schoolbook, make it more like parchment"): no ruling and no margin; a skin's uneven edge,
		# its cloudy tone, scraped patches, and the hair side's fine speckle
		var edge := _parch_edge(sheet)
		var shadow := PackedVector2Array()
		for q in edge:
			shadow.append(q + Vector2(4, 5))
		draw_colored_polygon(shadow, Color(0, 0, 0, 0.3))   # its shadow on the desk
		draw_colored_polygon(edge, PARCH)
		for k in 14:   # cloudy tone: broad soft patches, darker and lighter, the skin's own
			var h := _h(k, 59)
			var at := sheet.position + Vector2(float(h % 997) / 997.0 * sheet.size.x, float((h >> 9) % 991) / 991.0 * sheet.size.y)
			var r := 24.0 + float(h % 37)
			var c := Color(0.55, 0.38, 0.17, 0.012) if k % 3 != 0 else Color(1.0, 0.97, 0.88, 0.018)
			for ring in 8:   # (many faint rings, so the cloud has no edge)
				draw_circle(at + Vector2(ring * 1.5, -ring), r * (1.0 - 0.11 * ring), c)
		var n := 10
		for b in n:   # a little darker toward its foot
			var y0: float = sheet.position.y + sheet.size.y * float(b) / n
			draw_rect(Rect2(sheet.position.x + 6.0, y0, sheet.size.x - 12.0, sheet.size.y / n + 1.0), Color(PARCH_DARK, float(b) / float(n - 1) * 0.22))
		for k in 3:   # scraped patches, paler where the knife went over
			var h := _h(k, 73)
			var at := sheet.position + Vector2(30.0 + float(h % 991) / 991.0 * (sheet.size.x - 60.0), 30.0 + float((h >> 9) % 983) / 983.0 * (sheet.size.y - 60.0))
			draw_rect(Rect2(at, Vector2(28 + h % 30, 10 + (h >> 4) % 12)), Color(1.0, 0.98, 0.9, 0.12))
		for k in 140:   # the hair side's speckle
			var h := _h(k, 79)
			var at := sheet.position + Vector2(float(h % 997) / 997.0 * sheet.size.x, float((h >> 9) % 991) / 991.0 * sheet.size.y)
			draw_rect(Rect2(at, Vector2(1, 1)), Color(0.42, 0.28, 0.14, 0.18))
		for k in 60:   # fibres, fewer and fainter than paper's
			var h := _h(k, 61)
			var at := sheet.position + Vector2(float(h % 997) / 997.0 * sheet.size.x, float((h >> 9) % 991) / 991.0 * sheet.size.y)
			draw_rect(Rect2(at, Vector2(3 + h % 7, 1)), Color(0.62, 0.48, 0.3, 0.14))
		for k in 7:   # foxing
			var h := _h(k, 67)
			var at := sheet.position + Vector2(float(h % 991) / 991.0 * sheet.size.x, float((h >> 9) % 983) / 983.0 * sheet.size.y)
			draw_circle(at, 3.0 + h % 5, Color(0.6, 0.4, 0.18, 0.12))
		draw_polyline(edge + PackedVector2Array([edge[0]]), Color(0.45, 0.29, 0.12, 0.5), 2.0)   # its edge browned with handling
		var inner := PackedVector2Array()
		var mid := sheet.get_center()
		for q in edge:
			inner.append(q.lerp(mid, 6.0 / maxf(1.0, q.distance_to(mid))))
		draw_polyline(inner + PackedVector2Array([inner[0]]), Color(0.5, 0.33, 0.15, 0.14), 4.0)
		# the inkwell at the foot, the quill standing in it, a blot or two beside
		var well := Vector2(sheet.end.x - 46.0, sheet.end.y - 40.0)
		draw_circle(well + Vector2(2, 4), 17.0, Color(0, 0, 0, 0.25))
		draw_circle(well, 16.0, Color("2a2a30"))
		draw_circle(well, 13.0, Color("3c3c46"))
		draw_circle(well + Vector2(-5, -5), 4.0, Color(1, 1, 1, 0.18))
		draw_circle(well, 7.0, INK_WET)
		var tip := well + Vector2(-2, -2)
		var top := well + Vector2(-52, -118)
		var dirv := (top - tip).normalized()
		var nrm := Vector2(-dirv.y, dirv.x)
		var vane := PackedVector2Array()
		for i in 13:   # the feather's vane, broadest past its middle
			var f := 0.32 + 0.68 * float(i) / 12.0
			vane.append(tip.lerp(top, f) + nrm * (sin(PI * (f - 0.32) / 0.68) * 11.0 + 1.0))
		for i in range(12, -1, -1):
			var f := 0.32 + 0.68 * float(i) / 12.0
			vane.append(tip.lerp(top, f) - nrm * (sin(PI * (f - 0.32) / 0.68) * 7.0 + 1.0))
		draw_colored_polygon(vane, Color("f4efe2"))
		draw_polyline(vane + PackedVector2Array([vane[0]]), Color("b8ad96"), 1.0)
		for i in 7:   # its barbs
			var f := 0.42 + 0.08 * i
			var p := tip.lerp(top, f)
			draw_line(p, p + (nrm * 9.0 + dirv * 6.0) * sin(PI * (f - 0.32) / 0.68), Color("cfc5b0"), 1.0)
		draw_line(tip, top, Color("8a7a60"), 2.0)   # the spine
		draw_line(tip, tip.lerp(top, 0.3), INK_WET, 2.0)   # the nib, wet with ink
		for k in 3:
			var h := _h(k, 71)
			draw_circle(well + Vector2(-30.0 - h % 40, 6.0 + (h >> 6) % 14), 1.5 + h % 3, Color(INK_WET, 0.8))

	## The calligraphy's sign: the letter to copy in faint pencil, the stroke put down in ink (a
	## wet core and its bleed into the page), the points as pricked marks, the first in red ochre.
	func _draw_letters() -> void:
		if playing and not _sign.is_empty():
			var fade: float = clampf(_left / _sign_time, 0.0, 1.0)
			for i in range(1, _sign.size()):
				if i in _breaks:
					continue   # 0.71: no line between one stroke and the next
				draw_line(_point(int(_sign[i - 1])), _point(int(_sign[i])), Color(PENCIL, 0.1 + 0.3 * fade), 3.0)
			for i in range(1, _reached):
				if i in _breaks:
					continue
				var a := _point(int(_sign[i - 1]))
				var b := _point(int(_sign[i]))
				draw_line(a, b, Color(INK_WET, 0.22), 13.0)
				draw_line(a, b, INK_WET, 7.0)
				draw_circle(a, 3.5, INK_WET)
				draw_circle(b, 3.5, INK_WET)
			if _drawing and _reached > 0:
				draw_line(_point(int(_sign[_reached - 1])), _finger, Color(INK_WET, 0.65), 5.0)
		for i in _grid * _grid:
			var p := _point(i)
			var idx := _sign.find(i)
			var lit: bool = idx >= 0 and idx < _reached
			var first: bool = playing and idx == _reached and (idx == 0 or (idx in _breaks and not _drawing))
			if lit:
				draw_circle(p, 9.0, INK_WET)
				draw_circle(p + Vector2(-2, -2), 2.0, Color(1, 1, 1, 0.25))   # the ink's wet shine
			else:
				draw_arc(p, 9.0, 0.0, TAU, 24, Color(PENCIL, 0.55), 2.0)
				draw_circle(p, 2.5, Color(PENCIL, 0.7))
			if first:
				draw_circle(p, 7.0, Color("a8361c"))
				draw_arc(p, 15.0 + 3.0 * sin(Time.get_ticks_msec() / 160.0), 0.0, TAU, 32, Color("a8361c", 0.75), 2.0)
			if playing and idx >= 0:
				draw_string(UI.font(700), p + Vector2(14, -10), str(idx + 1), HORIZONTAL_ALIGNMENT_LEFT, -1, UI.px(13), Color(PENCIL, 0.75) if idx >= _reached else Color("a8361c"))
		if playing:
			_time_bar(_left / _sign_time)
			_caption("Letter %d of %d" % [_sign_no + 1, SIGNS] + (" · lift, then the red point" if _at_break() and not _drawing else ""))

	func _draw_sign() -> void:
		if _scene() == "parchment":
			_draw_letters()
			return
		var glow := Color("7fb7d9")
		var bright := Color("d6f1ff")
		# The sign to copy, faint; what has been traced, bright, with light spilling from it.
		if playing and not _sign.is_empty():
			var fade: float = clampf(_left / _sign_time, 0.0, 1.0)
			for i in range(1, _sign.size()):
				if i in _breaks:
					continue   # 0.71: no line between one stroke and the next
				draw_line(_point(int(_sign[i - 1])), _point(int(_sign[i])), Color(glow, 0.14 + 0.36 * fade), 5.0)
			for i in range(1, _reached):
				if i in _breaks:
					continue
				draw_line(_point(int(_sign[i - 1])), _point(int(_sign[i])), Color(glow, 0.35), 15.0)
				draw_line(_point(int(_sign[i - 1])), _point(int(_sign[i])), bright, 6.0)
			if _drawing and _reached > 0:
				draw_line(_point(int(_sign[_reached - 1])), _finger, Color(bright, 0.7), 5.0)
		for i in _grid * _grid:
			var p := _point(i)
			var idx := _sign.find(i)
			var lit: bool = idx >= 0 and idx < _reached
			var first: bool = playing and idx == _reached and (idx == 0 or (idx in _breaks and not _drawing))
			if lit:
				draw_circle(p, 22.0, Color(glow, 0.25))
			# A standing stone seen from above: a dark rim, a grey face, a rune scratched in it.
			draw_circle(p + Vector2(0, 2), 14.0, Color(0, 0, 0, 0.35))
			draw_circle(p, 13.5, Color("4b5568"))
			draw_circle(p, 11.0, bright if lit else (Color("f2b33d") if first else Color("8b95a8")))
			draw_circle(p + Vector2(-3, -3), 4.0, Color(1, 1, 1, 0.25))
			var rune := Color("17203a") if lit or first else Color("5d6679")
			for seg in RUNES[i % RUNES.size()]:   # 0.31+ (playtest: "make the runes different"): each stone its own sign
				draw_line(p + Vector2(seg[0], seg[1]), p + Vector2(seg[2], seg[3]), rune, 2.0)
			if first:
				draw_arc(p, 19.0 + 3.0 * sin(Time.get_ticks_msec() / 160.0), 0.0, TAU, 32, Color("f2b33d", 0.8), 2.0)
			if playing and idx >= 0:  # the order, beside each point of the sign
				draw_string(UI.font(700), p + Vector2(16, -10), str(idx + 1), HORIZONTAL_ALIGNMENT_LEFT, -1, UI.px(13), Color("9fb0cc") if idx >= _reached else Color("f2b33d"))
		if playing:
			_time_bar(_left / _sign_time)
			_caption("Sign %d of %d" % [_sign_no + 1, SIGNS] + (" · lift, then the bright stone" if _at_break() and not _drawing else ""))

	## A log lying on its side: bark, a lighter top, grain, and the sawn rings at each end.
	func _log(r: Rect2, wood: Color, edge: Color) -> void:
		draw_rect(r, wood)
		draw_rect(Rect2(r.position, Vector2(r.size.x, r.size.y * 0.28)), wood.lightened(0.14))
		draw_rect(Rect2(r.position + Vector2(0, r.size.y * 0.8), Vector2(r.size.x, r.size.y * 0.2)), wood.darkened(0.16))
		var k := 0
		var x := r.position.x + 14.0
		while x < r.end.x - 14.0:
			draw_rect(Rect2(x, r.position.y + r.size.y * (0.4 + 0.2 * ((k * 7) % 3) / 2.0), 10 + (k * 5) % 9, 2), wood.darkened(0.22))
			x += 26.0
			k += 1
		for end_x in [r.position.x, r.end.x - 9.0]:
			if r.size.x > 22.0:
				draw_rect(Rect2(end_x, r.position.y, 9, r.size.y), Color("e3c48e"))
				draw_rect(Rect2(end_x + 2, r.position.y + 3, 5, r.size.y - 6), Color("c9a26a"))
				draw_rect(Rect2(end_x + 4, r.position.y + r.size.y * 0.5 - 1, 1, 2), INK)
		draw_rect(r, edge, false, 2.0)

	func _draw_wall() -> void:
		var course_h: float = (size.y - 24.0) / float(_courses + 2)
		var wood := Color("a9794a")
		draw_rect(Rect2(0, size.y - 10.0, size.x, 10.0), Color("7fae52"))   # the ground
		draw_rect(Rect2(0, size.y - 10.0, size.x, 2.0), Color("5f8f3d"))
		for i in _widths.size():
			var c: Array = _widths[i]
			# 0.71: the wall sways in the wind at tier 3, its foot leaning least
			var lean: float = _sway * size.x * (0.35 + 0.65 * float(i) / float(maxi(1, _widths.size() - 1)))
			if i == _widths.size() - 1:
				lean = _sway * size.x   # the top course is where the beam must land
			_log(Rect2(float(c[0]) * size.x + lean, size.y - 10.0 - (i + 1) * course_h, float(c[1]) * size.x, course_h - 2.0), wood if i % 2 == 0 else wood.darkened(0.1), INK)
		if playing:
			var r := Rect2(_beam_x * size.x, size.y - 10.0 - (_widths.size() + 1) * course_h - 6.0, _beam_w * size.x, course_h - 2.0)
			draw_rect(Rect2(r.position.x + 4, size.y - 12.0, r.size.x - 8, 2), Color(0, 0, 0, 0.18))   # its shadow on the ground
			if tier >= 1:   # 0.71: the rope it swings on
				draw_line(Vector2(r.get_center().x, 0), Vector2(r.get_center().x, r.position.y), Color("6b4a2e"), 2.0)
				draw_line(Vector2(r.get_center().x, r.position.y), r.position + Vector2(6, 0), Color("6b4a2e"), 2.0)
				draw_line(Vector2(r.get_center().x, r.position.y), Vector2(r.end.x - 6, r.position.y), Color("6b4a2e"), 2.0)
			_log(r, wood.lightened(0.12), Palette.HEARTH)
			_caption("Course %d of %d" % [_widths.size(), _courses])

	## The bar the strike and the beat are played along: [left, width, y, height].
	func _bar() -> Rect2:
		return Rect2(16.0, size.y * 0.5 - 22.0, size.x - 32.0, 44.0)

	## 0.71: a zone's rect on the bar, about its centre.
	func _zone_rect(centre: float) -> Rect2:
		var bar := _bar()
		return Rect2(bar.position.x + (centre - _zone_w * 0.5) * bar.size.x, bar.position.y, _zone_w * bar.size.x, bar.size.y)

	## The zones drawn this blow (the second from tier 2).
	func _zone_centres() -> Array:
		return [_zone] if _zone2 < 0.0 else [_zone, _zone2]

	## 1.1: the arrows stuck in the range's targets as they stand now: [[target centre, where the arrow
	## went in, the target's radius]] (what `_draw_strike` draws, and the check reads).
	func stuck_points() -> Array:
		var out := []
		if game != "strike" or _scene() != "range":
			return out
		var bar := _bar()
		var tr: float = maxf(12.0, _zone_w * bar.size.x * 0.5)
		var zs := _zone_centres()
		for i in mini(zs.size(), _stuck.size()):
			var tc := Vector2(_zone_rect(float(zs[i])).get_center().x, bar.position.y + bar.size.y * 0.5)
			for a in _stuck[i]:
				out.append([tc, tc + Vector2(float(a[0]), float(a[1])) * tr, tr])
		return out

	func _draw_strike() -> void:
		var bar := _bar()
		var scene := _scene()
		var zone := Color(String(opts.get("zone", "f08a2a")))
		var zr := Rect2(bar.position.x + (_zone - _zone_w * 0.5) * bar.size.x, bar.position.y, _zone_w * bar.size.x, bar.size.y)
		var mx: float = bar.position.x + _mark * bar.size.x
		var show_mark: bool = playing and _pause <= 0.0
		match scene:
			"forge":   # a bar of iron on the anvil: grey where it's cold, glowing where it's hot
				# The anvil: a face with a horn, a waist, a foot; on a block.
				draw_rect(Rect2(bar.position.x + bar.size.x * 0.12, bar.end.y - 8, bar.size.x * 0.7, 26), Color("55575f"))
				draw_rect(Rect2(bar.position.x + bar.size.x * 0.12, bar.end.y - 8, bar.size.x * 0.7, 5), Color("8a8c94"))
				draw_colored_polygon(PackedVector2Array([Vector2(bar.position.x + bar.size.x * 0.82, bar.end.y - 8), Vector2(bar.end.x, bar.end.y), Vector2(bar.position.x + bar.size.x * 0.82, bar.end.y + 18)]), Color("55575f"))
				draw_rect(Rect2(bar.position.x + bar.size.x * 0.34, bar.end.y + 18, bar.size.x * 0.28, 30), Color("3c3c42"))
				draw_rect(Rect2(bar.position.x + bar.size.x * 0.24, bar.end.y + 48, bar.size.x * 0.48, 16), Color("4a4a50"))
				draw_rect(Rect2(bar.position.x + bar.size.x * 0.18, bar.end.y + 64, bar.size.x * 0.6, 60), Color("6b4a2e"))
				draw_rect(Rect2(bar.position.x + bar.size.x * 0.18, bar.end.y + 64, bar.size.x * 0.6, 6), Color("8a6238"))
				var iron := Rect2(bar.position.x, bar.position.y + 10, bar.size.x, bar.size.y - 20)
				draw_rect(iron, Color("6e7078"))
				draw_rect(Rect2(iron.position, Vector2(iron.size.x, 5)), Color("8a8c94"))
				if _decoy >= 0.0:   # 0.71: a dull red spot, too cool to work
					var cool := Rect2(_zone_rect(_decoy).position.x, iron.position.y, zr.size.x, iron.size.y)
					draw_rect(cool, Color("8a2e1c"))
					draw_rect(Rect2(cool.position.x + cool.size.x * 0.3, cool.position.y, cool.size.x * 0.4, cool.size.y), Color("a8402a"))
					for k in 4:   # flakes of scale on it
						draw_rect(Rect2(cool.position.x + 3 + (k * 11) % maxi(4, int(cool.size.x - 6)), cool.position.y + 3 + (k % 2) * 9, 4, 3), Color("4a2a20"))
				for zc in _zone_centres():
					var hot := Rect2(_zone_rect(zc).position.x, iron.position.y, zr.size.x, iron.size.y)
					draw_rect(hot.grow(6.0), Color(zone, 0.25))
					draw_rect(hot, zone)
					draw_rect(Rect2(hot.position.x + hot.size.x * 0.3, hot.position.y, hot.size.x * 0.4, hot.size.y), Color("ffd66b"))
					draw_rect(Rect2(hot.position.x + hot.size.x * 0.44, hot.position.y, hot.size.x * 0.12, hot.size.y), Color("fff6cf"))
				draw_rect(iron, INK, false, 2.0)
				for h in _hits:
					var hx: float = bar.position.x + float(h) * bar.size.x
					for k in 7:   # sparks where the blow fell
						var a := -PI * (0.15 + 0.7 * float(k) / 6.0)
						draw_rect(Rect2(Vector2(hx, iron.position.y) + Vector2(cos(a), sin(a)) * (10.0 + 4.0 * (k % 3)), Vector2(3, 3)), Color("ffd66b"))
				if show_mark:   # the hammer
					_zoom(Vector2(mx, bar.position.y), 2.0)
					draw_rect(Rect2(mx - 2, bar.position.y - 46, 5, 34), Color("8a6238"))
					draw_rect(Rect2(mx - 13, bar.position.y - 20, 26, 16), Color("55575f"))
					draw_rect(Rect2(mx - 13, bar.position.y - 20, 26, 4), Color("8a8c94"))
					draw_rect(Rect2(mx - 13, bar.position.y - 20, 26, 16), INK, false, 2.0)
			"pot":   # a spit of doneness: raw at one end, burnt at the other, just right in between
				for k in 24:
					var f := float(k) / 23.0
					draw_rect(Rect2(bar.position.x + bar.size.x * k / 24.0, bar.position.y + 8, bar.size.x / 24.0 + 1, bar.size.y - 16), Color("e9c9a0").lerp(Color("3a2416"), f))
				if _decoy >= 0.0:   # 0.71: where it smokes, it's catching
					var dr := _zone_rect(_decoy)
					draw_rect(Rect2(dr.position.x, bar.position.y + 4, dr.size.x, bar.size.y - 8), Color("4a4440", 0.9))
					for k in 3:
						var pp := fmod(_t * 0.7 + k * 0.33, 1.0)
						draw_circle(Vector2(dr.position.x + dr.size.x * (0.25 + 0.25 * k), bar.position.y - 2 - pp * 18.0), 4.0 + pp * 4.0, Color(0.55, 0.55, 0.55, 0.6 * (1.0 - pp)))
				for zc in _zone_centres():
					var zz := _zone_rect(zc)
					draw_rect(Rect2(zz.position.x, bar.position.y + 4, zz.size.x, bar.size.y - 8), Color(zone, 0.9))
					draw_rect(Rect2(zz.position.x + zz.size.x * 0.4, bar.position.y + 4, zz.size.x * 0.2, bar.size.y - 8), Color("f6dc8a"))
				draw_rect(Rect2(bar.position.x, bar.position.y + 8, bar.size.x, bar.size.y - 16), INK, false, 2.0)
				for h in _hits:
					var hx: float = bar.position.x + float(h) * bar.size.x
					draw_rect(Rect2(hx - 2, bar.position.y - 6, 4, bar.size.y + 12), Palette.PANEL)
				if show_mark:   # the pot, steaming
					_zoom(Vector2(mx, bar.position.y), 1.9)
					draw_rect(Rect2(mx - 14, bar.position.y - 30, 28, 20), Color("3c3c42"))
					draw_rect(Rect2(mx - 17, bar.position.y - 32, 34, 5), Color("55575f"))
					draw_rect(Rect2(mx - 2, bar.position.y - 10, 4, 10), Color("3c3c42"))
					for k in 3:
						var pp := fmod(_t * 0.9 + k * 0.33, 1.0)
						draw_rect(Rect2(mx - 8 + k * 7 + sin(pp * 6.0) * 2.0, bar.position.y - 36 - pp * 22.0, 4, 4), Color(1, 1, 1, 0.6 * (1.0 - pp)))
			"range":   # the butts: a straw target drifting along the hedge, your arrow below
				draw_rect(Rect2(bar.position.x, bar.end.y - 6, bar.size.x, 8), Color("5f8f3d"))
				var tr: float = maxf(12.0, zr.size.x * 0.5)
				var tc := Vector2(zr.position.x + zr.size.x * 0.5, bar.position.y + bar.size.y * 0.5)
				if _decoy >= 0.0:   # 0.71: another archer's target, painted white: leave it
					var dc := Vector2(_zone_rect(_decoy).get_center().x, tc.y)
					draw_rect(Rect2(dc.x - 3, dc.y, 6, bar.size.y * 0.5 + 8), Color("8a6238"))
					draw_circle(dc, tr, Color("f4f4ee"))
					draw_circle(dc, tr * 0.72, Color("c9ccd4"))
					draw_circle(dc, tr * 0.44, Color("f4f4ee"))
					draw_circle(dc, tr * 0.2, Color("9a9ca4"))
					draw_arc(dc, tr, 0.0, TAU, 28, INK, 2.0)
				for zc in _zone_centres():
					tc = Vector2(_zone_rect(zc).get_center().x, tc.y)
					draw_rect(Rect2(tc.x - 3, tc.y, 6, bar.size.y * 0.5 + 8), Color("8a6238"))
					draw_circle(tc, tr, Color("e9d8b0"))
					draw_circle(tc, tr * 0.72, zone)
					draw_circle(tc, tr * 0.44, Color("e9d8b0"))
					draw_circle(tc, tr * 0.2, Color("f2b33d"))
					draw_arc(tc, tr, 0.0, TAU, 28, INK, 2.0)
				for h in _hits:   # (1.1: a miss, where it fell; a hit is stuck in its target below)
					var hx: float = bar.position.x + float(h) * bar.size.x
					draw_rect(Rect2(hx - 1, tc.y - 14, 3, 20), INK)
					draw_rect(Rect2(hx - 4, tc.y + 4, 9, 4), Color("c2541a"))
				for sp in stuck_points():   # 1.1: each hit stays in its target, the shaft and fletching out toward you
					var at: Vector2 = sp[1]
					draw_rect(Rect2(at.x - 1, at.y, 3, 16), Color("8a6238"))
					draw_rect(Rect2(at.x - 4, at.y + 12, 3, 6), Color("c2541a"))
					draw_rect(Rect2(at.x + 2, at.y + 12, 3, 6), Color("c2541a"))
					draw_circle(at, 1.6, INK)
				if show_mark:   # the arrow, nocked and pointing up the range
					_zoom(Vector2(mx, bar.end.y), 1.8)
					draw_rect(Rect2(mx - 1, bar.end.y + 14, 3, 44), Color("8a6238"))
					draw_colored_polygon(PackedVector2Array([Vector2(mx - 7, bar.end.y + 18), Vector2(mx + 8, bar.end.y + 18), Vector2(mx + 0.5, bar.end.y + 4)]), Color("55575f"))
					draw_rect(Rect2(mx - 5, bar.end.y + 50, 4, 10), Color("c2541a"))
					draw_rect(Rect2(mx + 2, bar.end.y + 50, 4, 10), Color("c2541a"))
					draw_line(Vector2(mx + 0.5, bar.end.y), Vector2(mx + 0.5, bar.position.y), Color(INK, 0.25), 1.0)
			_:   # the bench: a length of wood, a chalk mark, the blade
				_log(Rect2(bar.position.x, bar.position.y + 6, bar.size.x, bar.size.y - 12), Color("b98a55"), INK)
				if _decoy >= 0.0:   # 0.71: a knot in the grain: cut there and it splits
					var kc := Vector2(_zone_rect(_decoy).get_center().x, bar.position.y + bar.size.y * 0.5)
					var kw: float = maxf(10.0, zr.size.x * 0.45)
					draw_set_transform(kc, 0.0, Vector2(1.0, 0.55))
					draw_circle(Vector2.ZERO, kw, Color("6b4423"))
					draw_arc(Vector2.ZERO, kw * 0.7, 0.0, TAU, 24, Color("3e2614"), 2.0)
					draw_circle(Vector2.ZERO, kw * 0.35, Color("3e2614"))
					draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
				for zc in _zone_centres():
					var zz := _zone_rect(zc)
					draw_rect(Rect2(zz.position.x, bar.position.y + 6, zz.size.x, bar.size.y - 12), Color(1, 1, 1, 0.35))
					draw_rect(Rect2(zz.position.x + zz.size.x * 0.5 - 2, bar.position.y + 2, 4, bar.size.y - 4), Color("fbfbf0"))
				for h in _hits:
					var hx: float = bar.position.x + float(h) * bar.size.x
					draw_rect(Rect2(hx - 1, bar.position.y + 6, 3, bar.size.y - 12), INK)
					for k in 4:   # shavings
						draw_rect(Rect2(hx - 10 + k * 6, bar.end.y + 2 + (k % 2) * 4, 5, 2), Color("e3c48e"))
				if show_mark:   # the knife
					_zoom(Vector2(mx, bar.position.y), 1.8)
					draw_colored_polygon(PackedVector2Array([Vector2(mx - 6, bar.position.y - 30), Vector2(mx + 6, bar.position.y - 30), Vector2(mx + 6, bar.position.y - 4), Vector2(mx, bar.position.y + 4), Vector2(mx - 6, bar.position.y - 8)]), Color("c9ccd4"))
					draw_rect(Rect2(mx - 6, bar.position.y - 30, 3, 24), Color("f0f2f6"))
					draw_rect(Rect2(mx - 7, bar.position.y - 50, 14, 20), Color("8a6238"))
					draw_rect(Rect2(mx - 7, bar.position.y - 50, 14, 20), INK, false, 2.0)
		_unzoom()
		if playing:
			_caption("%d of %d" % [mini(_round + 1, int(opts.get("rounds", 5))), int(opts.get("rounds", 5))])

	func _draw_beat() -> void:
		var bar := _bar()
		var mid_y: float = bar.position.y + bar.size.y * 0.5
		var milk: bool = _scene() == "milk"
		var mx: float = bar.position.x + _mark * bar.size.x
		if milk:   # a rail in the byre, a pail at each mark
			draw_rect(Rect2(bar.position.x, mid_y - 4, bar.size.x, 8), Color("6b4a2e"))
			draw_rect(Rect2(bar.position.x, mid_y - 4, bar.size.x, 2), Color("8a6238"))
		else:      # the furrow, turned earth either side
			draw_rect(Rect2(bar.position.x, mid_y - 9, bar.size.x, 18), Color("5e4026"))
			draw_rect(Rect2(bar.position.x, mid_y - 9, bar.size.x, 3), Color("75502f"))
			draw_rect(Rect2(bar.position.x, mid_y + 6, bar.size.x, 3), Color("4a3220"))
		for i in _marks.size():
			var x: float = bar.position.x + float(_marks[i]) * bar.size.x
			var done: bool = i < _hit.size() and float(_hit[i]) >= 0.0
			if i < _rests.size() and bool(_rests[i]):   # 0.71: one to leave
				if milk:   # a pail knocked on its side, a warning about it
					draw_rect(Rect2(x - 16, mid_y + 6, 32, 24), Color(Palette.DANGER, 0.22))
					draw_rect(Rect2(x - 12, mid_y + 12, 24, 13), Color("8a8c94"))
					draw_rect(Rect2(x + 9, mid_y + 10, 4, 17), Color("55575f"))
					draw_rect(Rect2(x - 12, mid_y + 12, 24, 13), INK, false, 2.0)
					draw_rect(Rect2(x - 22, mid_y + 22, 12, 3), Color("fbfbf0"))   # spilt
				else:      # a stone in the row
					draw_circle(Vector2(x, mid_y + 1), 10.0, Color("6e6a62"))
					draw_circle(Vector2(x - 3, mid_y - 3), 4.0, Color("9a958a"))
					draw_arc(Vector2(x, mid_y + 1), 10.0, 0.0, TAU, 20, INK, 1.5)
				if done:   # tapped all the same
					draw_line(Vector2(x - 8, mid_y - 18), Vector2(x + 8, mid_y - 2), Palette.DANGER, 3.0)
					draw_line(Vector2(x + 8, mid_y - 18), Vector2(x - 8, mid_y - 2), Palette.DANGER, 3.0)
				continue
			if milk:
				draw_rect(Rect2(x - 9, mid_y + 6, 18, 18), Color("8a8c94"))
				draw_rect(Rect2(x - 11, mid_y + 4, 22, 4), Color("55575f"))
				draw_rect(Rect2(x - 7, mid_y + 9 + (0.0 if done else 11.0), 14, 13.0 if done else 2.0), Color("fbfbf0"))
				draw_rect(Rect2(x - 9, mid_y + 6, 18, 18), INK, false, 2.0)
			else:
				draw_circle(Vector2(x, mid_y), 6.0, Color("3a2416"))
				if done:   # a seedling where the seed fell
					draw_rect(Rect2(x - 1, mid_y - 12, 2, 12), Color("5f8f3d"))
					draw_rect(Rect2(x - 7, mid_y - 16, 6, 5), Color("8fc45c"))
					draw_rect(Rect2(x + 1, mid_y - 19, 6, 5), Color("a9d672"))
				else:
					draw_arc(Vector2(x, mid_y), 9.0, 0.0, TAU, 20, Color(Palette.PANEL, 0.7), 1.5)
		for t in _taps:
			var x: float = bar.position.x + float(t) * bar.size.x
			if milk:
				draw_rect(Rect2(x - 1, mid_y - 16, 3, 8), Color("fbfbf0"))
			else:
				draw_rect(Rect2(x - 2, mid_y - 2, 4, 4), Color("e6c84a"))
		if playing:
			_zoom(Vector2(mx, bar.position.y), 1.8)
			if milk:   # the hand, a drop falling from it
				draw_rect(Rect2(mx - 8, bar.position.y - 30, 16, 14), Color("e9c9a0"))
				draw_rect(Rect2(mx - 8, bar.position.y - 30, 16, 14), INK, false, 2.0)
				draw_rect(Rect2(mx - 2, bar.position.y - 16, 4, 8), Color("e9c9a0"))
				draw_rect(Rect2(mx - 1, bar.position.y - 6 + fmod(_t * 60.0, 14.0), 3, 5), Color("fbfbf0"))
			else:      # the seed pouch
				draw_colored_polygon(PackedVector2Array([Vector2(mx - 11, bar.position.y - 34), Vector2(mx + 11, bar.position.y - 34), Vector2(mx + 8, bar.position.y - 12), Vector2(mx - 8, bar.position.y - 12)]), Color("b98a55"))
				draw_rect(Rect2(mx - 8, bar.position.y - 38, 16, 5), Color("8a6238"))
				draw_colored_polygon(PackedVector2Array([Vector2(mx - 4, bar.position.y - 12), Vector2(mx + 4, bar.position.y - 12), Vector2(mx, bar.position.y - 4)]), Color("8a6238"))
			_unzoom()
			draw_line(Vector2(mx, bar.position.y - 4), Vector2(mx, bar.end.y), Color(Palette.PANEL, 0.5), 2.0)
			_caption("Pass %d of %d" % [_pass + 1, int(opts.get("passes", 2))])

	# --- the oak (0.99) ---------------------------------------------------------------------------

	## The trunk the song climbs: [centre x, the roots' y, the crown's y, half its width].
	func _trunk() -> Array:
		return [size.x * 0.5, size.y * 0.86, size.y * 0.2, 20.0]

	## Where a place on the song (0 the roots, 1 the crown) is on the trunk: the line runs up it.
	func grow_y(f: float) -> float:
		var t := _trunk()
		return lerpf(float(t[1]) - 14.0, float(t[2]) + 18.0, clampf(f, 0.0, 1.0))

	## The moving line's ends (0.99, the designer: "running vertically"): across the trunk, at the
	## song's height; it climbs as the round goes.
	func line_ends() -> Array:
		var t := _trunk()
		var y := grow_y(_mark)
		return [Vector2(float(t[0]) - float(t[3]) - 26.0, y), Vector2(float(t[0]) + float(t[3]) + 26.0, y)]

	## Which side of the trunk a bud is on (left for even marks).
	func _side_of(i: int) -> float:
		return -1.0 if i % 2 == 0 else 1.0

	func _draw_grow() -> void:
		if size.x < 60.0 or size.y < 120.0:   # (not laid out yet: a zero-sized trunk won't triangulate)
			return
		var t := _trunk()
		var cx: float = t[0]
		var hw: float = t[3]
		var root_y: float = t[1]
		var top_y: float = t[2]
		var bark := Color("6b4a2e")
		var bark_dark := Color("4e3520")
		var bark_lit := Color("8a6440")
		# the roots spreading into the grass
		for k in 4:
			var d := -1.0 if k < 2 else 1.0
			var r := 1.0 + float(k % 2)
			draw_line(Vector2(cx + d * hw * 0.4, root_y - 6.0), Vector2(cx + d * (hw + 16.0 * r), root_y + 8.0 + 4.0 * r), bark_dark, 7.0)
		# the trunk, widening to its foot
		var pts := PackedVector2Array([Vector2(cx - hw * 0.8, top_y), Vector2(cx + hw * 0.8, top_y), Vector2(cx + hw * 1.15, root_y), Vector2(cx - hw * 1.15, root_y)])
		draw_colored_polygon(pts, bark)
		draw_rect(Rect2(cx - hw * 0.25, top_y, hw * 0.3, root_y - top_y), bark_lit)
		var y := top_y + 12.0
		while y < root_y - 8.0:   # furrows in the bark
			var hh := _h(int(y), 61)
			draw_line(Vector2(cx - hw * 0.6 + float(hh % 9), y), Vector2(cx - hw * 0.6 + float(hh % 9), y + 9.0), bark_dark, 2.0)
			draw_line(Vector2(cx + hw * 0.35 + float((hh >> 5) % 7), y + 5.0), Vector2(cx + hw * 0.35 + float((hh >> 5) % 7), y + 13.0), bark_dark, 2.0)
			y += 17.0
		# the crown
		for k in 7:
			var hh := _h(k, 67)
			var c := Vector2(cx + float((hh % 120) - 60), top_y - 6.0 + float((hh >> 8) % 30) - 15.0)
			draw_circle(c, 30.0 + float((hh >> 4) % 10), Color("4f8a34").lerp(Color("6ea544"), float(k) / 7.0))
		# the shoots sung out so far (earlier passes a little faded)
		for sh in _shoots:
			var i := int(sh[0])
			if i >= _marks.size():
				continue
			var grown := clampf((_t - float(sh[2])) / 0.6, 0.0, 1.0)
			_shoot(cx + _side_of(i) * hw * 0.95, grow_y(float(_marks[i])), _side_of(i), float(sh[1]) * grown)
		# the buds to sing to (and the knots to leave)
		for i in _marks.size():
			var by := grow_y(float(_marks[i]))
			var bx := cx + _side_of(i) * hw * 0.95
			var done: bool = i < _hit.size() and float(_hit[i]) >= 0.0
			if i < _rests.size() and bool(_rests[i]):   # a knot in the bark
				draw_circle(Vector2(cx + _side_of(i) * hw * 0.35, by), 9.0, Color(Palette.DANGER, 0.25))
				draw_circle(Vector2(cx + _side_of(i) * hw * 0.35, by), 6.0, bark_dark)
				draw_arc(Vector2(cx + _side_of(i) * hw * 0.35, by), 6.0, 0.0, TAU, 16, INK, 1.5)
				if done:   # sung at all the same: a jarred note
					draw_line(Vector2(bx - 7, by - 7), Vector2(bx + 7, by + 7), Palette.DANGER, 3.0)
					draw_line(Vector2(bx + 7, by - 7), Vector2(bx - 7, by + 7), Palette.DANGER, 3.0)
				continue
			if not done:
				draw_circle(Vector2(bx, by), 5.0, Color("8fc45c"))
				draw_arc(Vector2(bx, by), 9.0, 0.0, TAU, 18, Color(Palette.PANEL, 0.75), 1.5)
		if playing:   # the song rising: a bright band across the trunk
			var ends := line_ends()
			var a: Vector2 = ends[0]
			var b: Vector2 = ends[1]
			draw_line(a + Vector2(0, 3), b + Vector2(0, 3), Color("fff3b0", 0.35), 8.0)
			draw_line(a, b, Color("fff3b0"), 3.0)
			for k in 3:   # notes drifting off it
				var nx := lerpf(a.x, b.x, fposmod(_t * 0.4 + 0.33 * k, 1.0))
				draw_circle(Vector2(nx, a.y - 8.0 - 6.0 * sin(_t * 3.0 + k)), 2.5, Color("fff3b0"))
			_caption("Pass %d of %d" % [_pass + 1, int(opts.get("passes", 2))])

	## A shoot out of the bark at (x, y), toward `side`, as long and as green as `q` (0..1) says.
	func _shoot(x: float, y: float, side: float, q: float) -> void:
		if q <= 0.0:
			return
		var length := 14.0 + 46.0 * q
		var tip := Vector2(x + side * length, y - length * 0.45)
		var green := Color("a9b25a").lerp(Color("5fb33d"), q)
		draw_line(Vector2(x, y), tip, Color("6f8a3a"), 3.0)
		var n := 1 + int(q * 3.0)
		for k in n:
			var f := float(k + 1) / float(n + 1)
			var at := Vector2(x, y).lerp(tip, f)
			var up := -1.0 if k % 2 == 0 else 1.0
			draw_colored_polygon(PackedVector2Array([at, at + Vector2(side * 6.0, up * 7.0 - 4.0), at + Vector2(side * 12.0, -2.0)]), green)
		draw_circle(tip, 3.0 + 2.0 * q, green.lightened(0.15))

	func _draw_pick() -> void:
		for i in _cells.size():
			var r := _cell_rect(i, _cols, _cols)
			var c: Array = _cells[i]
			var centre := r.get_center()
			var rad: float = minf(r.size.x, r.size.y) * 0.42
			var tapped: bool = bool(c[1])
			draw_circle(centre + Vector2(0, rad * 0.75), rad * 0.8, Color(0, 0, 0, 0.14))   # its shadow
			var leaf := Color("3f7a3a") if not tapped else (Color("7fa06a") if bool(c[0]) else Color("8a7f5a"))
			# A bush: three clumps, a lighter crown.
			draw_circle(centre + Vector2(-rad * 0.45, rad * 0.2), rad * 0.62, leaf.darkened(0.12))
			draw_circle(centre + Vector2(rad * 0.45, rad * 0.2), rad * 0.62, leaf.darkened(0.06))
			draw_circle(centre + Vector2(0, -rad * 0.15), rad * 0.78, leaf)
			draw_circle(centre + Vector2(-rad * 0.2, -rad * 0.38), rad * 0.4, leaf.lightened(0.16))
			if not tapped:
				# 0.71: a good bush still green (tier 3) blushes red over its last second
				var ripe: float = clampf(1.0 - (float(c[3]) - _t), 0.0, 1.0) if bool(c[0]) else 1.0
				for k in 6:  # the berries: plain red on the good, pale-spotted on the bad (0.71: from tier 1, maybe only one or two)
					var a := TAU * float(k) / 6.0 + float(i)
					var bp := centre + Vector2(cos(a), sin(a) * 0.8) * rad * 0.52
					draw_circle(bp, rad * 0.17, Color("4f6a1c").lerp(Color("8a1f1c"), ripe))
					draw_circle(bp, rad * 0.14, Color("8fb83a").lerp(Color("c8322b"), ripe))
					if not bool(c[0]) and k < int(c[2]):
						draw_circle(bp + Vector2(-1.0, -1.0), rad * 0.08, Color("f4ead0"))
						draw_circle(bp + Vector2(2.0, 1.5), rad * 0.05, Color("f4ead0"))
					else:
						draw_circle(bp + Vector2(-1.5, -1.5), rad * 0.04, Color(1, 1, 1, 0.7))
			elif bool(c[4]):   # 0.71: picked green: spoilt
				for k in 3:
					draw_circle(centre + Vector2(-6 + k * 6, 2 - (k % 2) * 5), 4.0, Color("8fb83a"))
				draw_string(UI.font(700), centre + Vector2(-5, -8), "x", HORIZONTAL_ALIGNMENT_LEFT, -1, UI.px(18), Palette.DANGER)
			elif bool(c[0]):   # picked: a little heap of berries
				for k in 3:
					draw_circle(centre + Vector2(-6 + k * 6, 2 - (k % 2) * 5), 4.0, Color("c8322b"))
				draw_string(UI.font(700), centre + Vector2(-5, -8), "+", HORIZONTAL_ALIGNMENT_LEFT, -1, UI.px(18), Palette.PANEL)
			else:
				draw_string(UI.font(700), centre + Vector2(-5, 6), "x", HORIZONTAL_ALIGNMENT_LEFT, -1, UI.px(20), Palette.DANGER)
		if playing:
			_time_bar(_left / _pick_time)
			_caption("Tap the good bushes")

	func _draw_pairs() -> void:
		var kinds := [Color("4f8a3a"), Color("3f7fa8"), Color("b0502a"), Color("8a5fb0"), Color("2e2e33"), Color("c8502a")]
		for i in _cards.size():
			var r := _cell_rect(i, _pair_cols, _pair_rows)
			var c: Array = _cards[i]
			var up: bool = int(c[1]) != 0
			draw_rect(Rect2(r.position + Vector2(2, 4), r.size), Color(0, 0, 0, 0.2))
			if not up:   # a leather pouch: stitched, with a little leaf tooled in it
				draw_rect(r, Color("8a5a34"))
				draw_rect(Rect2(r.position, Vector2(r.size.x, 6)), Color("a06c40"))
				var x := r.position.x + 6.0
				while x < r.end.x - 6.0:
					draw_rect(Rect2(x, r.position.y + 9, 4, 2), Color("e3c48e"))
					draw_rect(Rect2(x, r.end.y - 11, 4, 2), Color("e3c48e"))
					x += 9.0
				var m := r.get_center()
				draw_colored_polygon(PackedVector2Array([m + Vector2(0, -10), m + Vector2(7, 0), m + Vector2(0, 10), m + Vector2(-7, 0)]), Color("74492a"))
				draw_rect(r, INK, false, 2.0)
				continue
			var ailment: bool = c.size() > 2 and int(c[2]) == 1
			draw_rect(r, Color("f0d8cc") if ailment else Palette.PANEL)   # 0.71: an ailment's card is rosy
			draw_rect(r.grow(-4.0), Color("c98a7a") if ailment else Color("e3c48e"), false, 1.0)
			draw_rect(r, INK, false, 2.0)
			var col: Color = kinds[int(c[0])]
			var mid := r.get_center()
			var s: float = minf(r.size.x, r.size.y) * 0.28
			if ailment:
				_draw_ailment(int(c[0]), mid, s)
			else:
				_draw_remedy(int(c[0]), mid, s, col)
			if int(c[1]) == 2:
				draw_rect(r.grow(1.0), Palette.GOOD, false, 3.0)
		if playing:
			_time_bar(_left / _pair_time)
			_caption("Find the pairs")

	## A remedy's picture on its card.
	func _draw_remedy(kind: int, mid: Vector2, s: float, col: Color) -> void:
		match kind:
			0:  # a leaf
				draw_colored_polygon(PackedVector2Array([mid + Vector2(0, -s * 1.2), mid + Vector2(s, 0), mid + Vector2(0, s * 1.2), mid + Vector2(-s, 0)]), col)
				draw_line(mid + Vector2(0, -s * 1.2), mid + Vector2(0, s * 1.2), col.darkened(0.3), 2.0)
				draw_line(mid, mid + Vector2(s * 0.6, -s * 0.3), col.darkened(0.3), 1.5)
				draw_line(mid, mid + Vector2(-s * 0.6, -s * 0.3), col.darkened(0.3), 1.5)
			1:  # a drop
				draw_circle(mid + Vector2(0, s * 0.3), s * 0.8, col)
				draw_colored_polygon(PackedVector2Array([mid + Vector2(0, -s * 1.2), mid + Vector2(s * 0.7, s * 0.1), mid + Vector2(-s * 0.7, s * 0.1)]), col)
				draw_circle(mid + Vector2(-s * 0.25, s * 0.2), s * 0.2, Color(1, 1, 1, 0.5))
			2:  # a binding
				draw_rect(Rect2(mid.x - s, mid.y - s * 0.35, s * 2.0, s * 0.7), Color("f4ead0"))
				draw_rect(Rect2(mid.x - s * 0.35, mid.y - s, s * 0.7, s * 2.0), Color("f4ead0"))
				draw_rect(Rect2(mid.x - s, mid.y - s * 0.35, s * 2.0, s * 0.7), col, false, 2.0)
				draw_rect(Rect2(mid.x - s * 0.35, mid.y - s, s * 0.7, s * 2.0), col, false, 2.0)
			3:  # a flower
				draw_rect(Rect2(mid.x - 1, mid.y, 2, s * 1.2), Color("4f8a3a"))
				for k in 5:
					var a := TAU * float(k) / 5.0
					draw_circle(mid + Vector2(cos(a), sin(a)) * s * 0.7, s * 0.45, col)
				draw_circle(mid, s * 0.35, Color("e6c84a"))
			4:  # 0.71: a lump of charcoal, for a poison
				draw_colored_polygon(PackedVector2Array([mid + Vector2(-s, -s * 0.2), mid + Vector2(-s * 0.4, -s * 0.8), mid + Vector2(s * 0.5, -s * 0.7),
						mid + Vector2(s, 0), mid + Vector2(s * 0.6, s * 0.7), mid + Vector2(-s * 0.6, s * 0.6)]), col)
				draw_line(mid + Vector2(-s * 0.4, -s * 0.8), mid + Vector2(-s * 0.1, s * 0.6), Color("55575f"), 1.5)
				draw_line(mid + Vector2(s * 0.5, -s * 0.7), mid + Vector2(s * 0.2, s * 0.1), Color("55575f"), 1.5)
				draw_circle(mid + Vector2(-s * 0.45, -s * 0.3), s * 0.15, Color(1, 1, 1, 0.3))
			5:  # 0.71: a fever draught, for a chill: a stoppered vial
				draw_rect(Rect2(mid.x - s * 0.55, mid.y - s * 0.4, s * 1.1, s * 1.5), col)
				draw_rect(Rect2(mid.x - s * 0.3, mid.y - s * 1.0, s * 0.6, s * 0.6), Color("e3c48e"))
				draw_rect(Rect2(mid.x - s * 0.35, mid.y - s * 1.2, s * 0.7, s * 0.3), Color("8a6238"))
				draw_rect(Rect2(mid.x - s * 0.4, mid.y - s * 0.25, s * 0.2, s * 1.0), Color(1, 1, 1, 0.4))
				draw_rect(Rect2(mid.x - s * 0.55, mid.y - s * 0.4, s * 1.1, s * 1.5), INK, false, 1.5)

	## 0.71: an ailment's picture (tier 3), to match to its remedy: a cut, a fever, a broken bone,
	## a troubled mind, a poison (the deathcap), a chill.
	func _draw_ailment(kind: int, mid: Vector2, s: float) -> void:
		match kind:
			0:  # a cut: skin, a red gash
				draw_circle(mid, s * 1.1, Color("e2b48f"))
				draw_line(mid + Vector2(-s * 0.7, s * 0.5), mid + Vector2(s * 0.7, -s * 0.5), Color("a01818"), 4.0)
				draw_circle(mid + Vector2(s * 0.2, s * 0.3), s * 0.12, Color("a01818"))
			1:  # a fever: a flushed face, heat rising off it
				draw_circle(mid + Vector2(0, s * 0.2), s * 0.9, Color("e2a08a"))
				draw_circle(mid + Vector2(-s * 0.45, s * 0.4), s * 0.22, Color("d8584a"))
				draw_circle(mid + Vector2(s * 0.45, s * 0.4), s * 0.22, Color("d8584a"))
				draw_line(mid + Vector2(-s * 0.4, s * 0.05), mid + Vector2(-s * 0.15, s * 0.05), INK, 2.0)
				draw_line(mid + Vector2(s * 0.15, s * 0.05), mid + Vector2(s * 0.4, s * 0.05), INK, 2.0)
				for k in 3:
					var x := mid.x + (k - 1) * s * 0.5
					draw_line(Vector2(x, mid.y - s * 0.85), Vector2(x + s * 0.12, mid.y - s * 1.25), Color("d8584a"), 2.0)
			2:  # a broken bone
				for half in [-1.0, 1.0]:
					var a := mid + Vector2(half * s * 0.15, half * s * 0.1)
					var b := mid + Vector2(half * s * 1.0, half * s * 0.7)
					draw_line(a, b, Color("f4ead0"), s * 0.35)
					draw_circle(b + Vector2(half * s * 0.05, -s * 0.15), s * 0.22, Color("f4ead0"))
					draw_circle(b + Vector2(-half * s * 0.12, s * 0.12), s * 0.22, Color("f4ead0"))
				draw_line(mid + Vector2(-s * 0.2, -s * 0.2), mid + Vector2(s * 0.2, s * 0.2), Color("a01818"), 2.0)
			3:  # a troubled mind: a dark cloud, rain under it
				for d in [Vector2(-s * 0.5, 0), Vector2(0, -s * 0.3), Vector2(s * 0.5, 0)]:
					draw_circle(mid + d, s * 0.5, Color("55575f"))
				for k in 3:
					draw_line(mid + Vector2((k - 1) * s * 0.45, s * 0.6), mid + Vector2((k - 1) * s * 0.45 - s * 0.15, s * 1.1), Color("3f7fa8"), 2.0)
			4:  # a poison: the deathcap, pale with a ring on its stem
				draw_rect(Rect2(mid.x - s * 0.18, mid.y - s * 0.1, s * 0.36, s * 1.1), Color("f4f0e0"))
				draw_rect(Rect2(mid.x - s * 0.32, mid.y + s * 0.25, s * 0.64, s * 0.14), Color("dcd6c0"))
				draw_colored_polygon(PackedVector2Array([mid + Vector2(-s, 0), mid + Vector2(-s * 0.6, -s * 0.8), mid + Vector2(0, -s), mid + Vector2(s * 0.6, -s * 0.8), mid + Vector2(s, 0)]), Color("c9d4a0"))
				draw_line(mid + Vector2(-s, 0), mid + Vector2(s, 0), INK, 1.5)
			5:  # a chill: a frost star
				for k in 3:
					var a := PI * float(k) / 3.0
					var d := Vector2(cos(a), sin(a)) * s
					draw_line(mid - d, mid + d, Color("3f7fa8"), 3.0)
				draw_circle(mid, s * 0.15, Color("3f7fa8"))

	func _draw_trail() -> void:
		var lit := -1
		if _showing:
			lit = int(_shown / STEP_SECONDS) - 1   # a beat of nothing, then a tile at a time
		for i in _fgrid * _fgrid:
			var r := _cell_rect(i, _fgrid, _fgrid)
			var idx := _trail.find(i)
			var stepped: bool = not _showing and idx >= 0 and idx < _stepped
			# A patch of forest floor: moss, a few fallen leaves; trodden pale once you've stepped there.
			draw_rect(r, Color("6f9a44") if not stepped else Color("b9c98a"))
			draw_rect(Rect2(r.position, Vector2(r.size.x, 4)), Color("82ad55") if not stepped else Color("c9d9a0"))
			for k in 3:
				var h := _h(i * 3 + k, 29)
				draw_rect(Rect2(r.position.x + 6 + h % int(maxf(8.0, r.size.x - 16)), r.position.y + 8 + (h >> 8) % int(maxf(8.0, r.size.y - 16)), 5, 3), Color("b0803a") if k == 0 else Color("5f8f3d"))
			draw_rect(r, Color(INK, 0.55), false, 2.0)
			var mid := r.get_center()
			var s: float = minf(r.size.x, r.size.y) * 0.16
			if _showing and idx >= 0 and idx == lit:   # a print: a pad and three toes
				draw_circle(mid + Vector2(0, s * 0.7), s * 0.75, Color("3a2416"))
				for d in [Vector2(-s, -s * 0.5), Vector2(0, -s * 0.95), Vector2(s, -s * 0.5)]:
					draw_circle(mid + d, s * 0.42, Color("3a2416"))
			elif _showing and lit >= 0 and _deer.find(i) == lit:   # 0.71: a deer's split hoof, paler: not the quarry
				for side in [-1.0, 1.0]:
					draw_colored_polygon(PackedVector2Array([mid + Vector2(side * s * 0.15, -s * 1.1), mid + Vector2(side * s * 0.75, -s * 0.2),
							mid + Vector2(side * s * 0.6, s * 0.9), mid + Vector2(side * s * 0.15, s * 0.9)]), Color("8a7a5a"))
			elif stepped:   # your own boot
				draw_rect(Rect2(mid.x - s * 0.5, mid.y - s * 1.1, s, s * 1.4), Color("75502f"))
				draw_rect(Rect2(mid.x - s * 0.5, mid.y + s * 0.5, s, s * 0.6), Color("5e4026"))
		var start := trail_start()
		if start >= 0:   # 0.91.1: where the trail begins, ringed in gold and gently pulsing
			var sr := _cell_rect(start, _fgrid, _fgrid)
			var glow: float = 0.55 + 0.35 * sin(_t * 4.0)
			draw_rect(sr, Color(START_GLOW, 0.22 * glow))
			draw_rect(sr.grow(-2.0), Color(START_GLOW, glow), false, 4.0)
		if playing:
			_caption(("Watch · trail %d of %d" if _showing else "Now you · trail %d of %d") % [_trail_no + 1, TRAILS])

	func _draw_guard() -> void:
		var c := size * 0.5
		var corners := [Vector2(0, 0), Vector2(size.x, 0), size, Vector2(0, size.y)]
		var dirs := [Vector2(0, -1), Vector2(1, 0), Vector2(0, 1), Vector2(-1, 0)]
		var feinting: bool = playing and _pause <= 0.0 and _feint_left > 0.0
		var coming := [] if feinting or not playing or _pause > 0.0 else ([_side] + ([_side2] if _side2 >= 0 else []))
		for sde in 4:
			var tri := PackedVector2Array([c, corners[sde], corners[(sde + 1) % 4]])
			if feinting and sde == _feint:   # 0.71: a feint: pale, the club only half raised
				draw_colored_polygon(tri, Color("b8c4d0", 0.4))
			elif sde in coming and not sde in _got:
				draw_colored_polygon(tri, Color("d9903a", 0.55))
			elif sde in _got and _pause <= 0.0:
				draw_colored_polygon(tri, Color(Palette.GOOD, 0.4))   # 0.71: one of two guarded
			elif _pause > 0.0 and (sde == _guarded or sde in _got):
				draw_colored_polygon(tri, Color(Palette.GOOD, 0.5) if sde in _got else Color(Palette.DANGER, 0.45))
			draw_polyline(PackedVector2Array([c, corners[sde]]), Color(INK, 0.35), 2.0)
		var frac: float = clampf(_blow_left / _blow_time, 0.0, 1.0)
		var reach: float = (minf(size.x, size.y) * 0.5 - 30.0)
		if feinting:
			_club(c, dirs[_feint], 46.0 + reach * 1.15, Color(1, 1, 1, 0.55))
		for sd in coming:   # the club coming in from that side, nearer as the ring closes
			if int(sd) == THRUST or sd in _got:
				continue
			_club(c, dirs[int(sd)], 46.0 + reach * frac, Color.WHITE)
		if not coming.is_empty() and not (coming.size() == 1 and _side == THRUST):
			draw_arc(c, 40.0 + 70.0 * frac, 0.0, TAU, 48, Palette.HEARTH, 3.0)   # the ring closes
		# Your shield in the middle: planks, an iron rim and boss.
		draw_circle(c + Vector2(2, 4), 36.0, Color(0, 0, 0, 0.2))
		draw_circle(c, 35.0, Color("55575f"))
		draw_circle(c, 31.0, Color("b98a55"))
		for k in [-18.0, -6.0, 6.0, 18.0]:
			draw_line(c + Vector2(k, -sqrt(maxf(0.0, 961.0 - k * k))), c + Vector2(k, sqrt(maxf(0.0, 961.0 - k * k))), Color("8a6238"), 2.0)
		draw_circle(c, 10.0, Color("8a8c94"))
		draw_circle(c + Vector2(-2, -2), 4.0, Color("c9ccd4"))
		if THRUST in coming:   # 0.71: a spear straight on: its head swells as it comes; the shield is the target
			draw_arc(c, SHIELD_REACH, 0.0, TAU, 48, Color("d9903a", 0.9), 4.0)
			var k: float = 6.0 + 26.0 * (1.0 - frac)
			draw_colored_polygon(PackedVector2Array([c + Vector2(0, -k * 1.4), c + Vector2(k * 0.6, 0), c + Vector2(0, k * 1.4), c + Vector2(-k * 0.6, 0)]), Color("8a8c94"))
			draw_line(c + Vector2(0, -k * 1.4), c + Vector2(0, k * 1.4), Color("c9ccd4"), 2.0)
			draw_arc(c, 40.0 + 70.0 * frac, 0.0, TAU, 48, Palette.HEARTH, 3.0)
		elif _pause > 0.0 and _side == THRUST:
			draw_arc(c, SHIELD_REACH, 0.0, TAU, 48, Color(Palette.GOOD, 0.8) if THRUST in _got else Color(Palette.DANGER, 0.8), 4.0)
		if playing:
			_caption("Blow %d of %d" % [mini(_blow + 1, BLOWS), BLOWS])

	# --- the talk (1.1) ---------------------------------------------------------------------------

	const SKIN := Color("e8b98f")
	const TUNIC := Color("5d7a9a")

	## Who you're talking with, in the middle; their words in a cloud above, growing as they talk;
	## your answer in a cloud of your own after; from tier 2 the three replies along the bottom.
	func _draw_talk() -> void:
		if _lines.is_empty() or size.x < 120.0:
			return
		var p := Vector2(size.x * 0.5, size.y * 0.42)
		var talking: bool = playing and not _your_turn and _pause <= 0.0 and _breathing <= 0.0
		var breath: bool = playing and _breathing > 0.0
		var md := mood()
		# the body: a tunic, shoulders, a belt
		draw_rect(Rect2(p.x - 50, p.y + 34, 100, 96), TUNIC)
		draw_rect(Rect2(p.x - 50, p.y + 34, 100, 8), TUNIC.lightened(0.15))
		draw_rect(Rect2(p.x - 50, p.y + 92, 100, 6), Color("a9794a"))   # a belt, its buckle
		draw_rect(Rect2(p.x - 6, p.y + 90, 12, 10), Color("c9ccd4"))
		draw_rect(Rect2(p.x - 10, p.y + 26, 20, 10), SKIN.darkened(0.1))   # the neck
		if breath:   # a hand raised: not done yet
			draw_rect(Rect2(p.x + 50, p.y - 22, 12, 64), TUNIC.darkened(0.1))
			draw_rect(Rect2(p.x + 46, p.y - 46, 20, 26), SKIN)
			for f in 4:
				draw_rect(Rect2(p.x + 46 + f * 5, p.y - 56, 4, 12), SKIN)
		# the head
		draw_rect(Rect2(p.x - 32, p.y - 34, 64, 62), SKIN)
		draw_rect(Rect2(p.x - 36, p.y - 42, 72, 16), Color("6b4a2e"))   # hair
		draw_rect(Rect2(p.x - 36, p.y - 30, 8, 30), Color("6b4a2e"))
		draw_rect(Rect2(p.x + 28, p.y - 30, 8, 30), Color("6b4a2e"))
		# eyes: on your turn they look to you (wide, the pupils low)
		for side in [-1.0, 1.0]:
			var e := Vector2(p.x + side * 13.0, p.y - 6.0)
			if _your_turn:
				draw_rect(Rect2(e - Vector2(6, 4), Vector2(12, 9)), Color("fbf6ea"))
				draw_rect(Rect2(e - Vector2(3, 0), Vector2(6, 5)), INK)
			else:
				draw_rect(Rect2(e - Vector2(4, 3), Vector2(8, 6)), INK)
			# brows by mood: level and high (glad), inner end up (low), inner end down (cross)
			var inner := e + Vector2(-side * 6.0, -10.0)
			var outer := e + Vector2(side * 7.0, -10.0)
			if md == 0:
				inner.y -= 2.0
				outer.y -= 2.0
			elif md == 1:
				inner.y -= 4.0
				outer.y += 1.0
			else:
				inner.y += 4.0
				outer.y -= 2.0
			draw_line(inner, outer, Color("4a3020"), 3.0)
		# the mouth: talking it opens and shuts; still, it shows the mood
		var m := Vector2(p.x, p.y + 14.0)
		if talking and sin(_t * 16.0) > -0.2:
			draw_rect(Rect2(m - Vector2(7, 3), Vector2(14, 8)), Color("6a2a22"))
		elif md == 0:
			draw_polyline(PackedVector2Array([m + Vector2(-11, -3), m + Vector2(-6, 2), m + Vector2(6, 2), m + Vector2(11, -3)]), Color("6a2a22"), 3.0)
		elif md == 1:
			draw_polyline(PackedVector2Array([m + Vector2(-10, 4), m + Vector2(-5, 0), m + Vector2(5, 0), m + Vector2(10, 4)]), Color("6a2a22"), 3.0)
			draw_rect(Rect2(p.x - 18, p.y + 2 + fmod(_t * 10.0, 14.0), 3, 5), Color("8fc6e8"))   # a tear
		else:
			draw_line(m + Vector2(-10, 1), m + Vector2(10, 1), Color("6a2a22"), 3.0)
			for side in [-1.0, 1.0]:   # flushed
				draw_rect(Rect2(p.x + side * 20.0 - 5, p.y + 4, 10, 5), Color(0.85, 0.3, 0.25, 0.5))
		# their words: a cloud that fills as they talk (and stops at a breath)
		var l: Array = _lines[_line] if _line < _lines.size() else [1.0, -1.0, 0]
		var cloud := Rect2(clampf(p.x - 10.0, 8.0, size.x - 180.0), maxf(28.0, p.y - 132.0), minf(170.0, size.x - 16.0), 74.0)
		var cut: bool = _pause > 0.0 and _answer == -1
		if playing and not _your_turn and (_pause <= 0.0 or cut):
			draw_rect(cloud, Palette.PANEL)
			draw_rect(cloud, Palette.BUTTON_BORDER, false, 2.0)
			draw_colored_polygon(PackedVector2Array([Vector2(cloud.position.x + 26, cloud.end.y), Vector2(cloud.position.x + 46, cloud.end.y),
					Vector2(p.x - 4, p.y - 40)]), Palette.PANEL)
			var said: int = ceili(9.0 * clampf(_spoken / maxf(0.1, float(l[0])), 0.0, 1.0))
			var at := cloud.position + Vector2(12, 14)
			for k in said:
				var w := 10.0 + float(_h(k + _line * 17, 71) % 26)
				if at.x + w > cloud.end.x - 10.0:
					at = Vector2(cloud.position.x + 12, at.y + 16)
				if at.y > cloud.end.y - 10.0:
					break
				draw_rect(Rect2(at, Vector2(w, 5)), Color(INK, 0.75))
				at.x += w + 6.0
			if breath:   # a breath: they've stopped, but they're not done
				if at.x + 30.0 > cloud.end.x - 8.0:
					at = Vector2(cloud.position.x + 12, at.y + 16)
				for k in 3:
					draw_circle(Vector2(at.x + 4 + k * 9, at.y + 3), 2.5, Color(INK, 0.35 + 0.3 * sin(_t * 6.0 + k)))
			if cut:   # cut in on: their words broken off
				draw_line(cloud.position + Vector2(8, cloud.size.y - 10), cloud.end - Vector2(8, cloud.size.y - 10), Palette.DANGER, 4.0)
		# your answer, in a cloud of your own
		if _pause > 0.0:
			var mine := Rect2(10.0, p.y + 62.0, 118.0, 46.0)
			var col: Color = Palette.GOOD if _answer_q >= 0.75 else (Palette.HEARTH if _answer_q > 0.0 else Palette.DANGER)
			draw_rect(mine, Palette.PANEL)
			draw_rect(mine, col, false, 3.0)
			if _answer >= 0 and tier >= 2:
				_reply_icon(_answer, mine.position + Vector2(24, 23), 1.0)
				draw_string(UI.font(600), mine.position + Vector2(44, 29), String(TALK_REPLIES[_answer]), HORIZONTAL_ALIGNMENT_LEFT, -1, UI.px(14), INK)
			elif _answer >= 0:   # (below tier 2 any answer fits: your words, as theirs are drawn)
				for k in 3:
					draw_rect(Rect2(mine.position + Vector2(12 + k * 34, 20), Vector2(26 - (k % 2) * 6, 5)), Color(INK, 0.75))
			else:
				draw_string(UI.font(700), mine.position + Vector2(14, 30), "But..." if _answer == -1 else "...", HORIZONTAL_ALIGNMENT_LEFT, -1, UI.px(16), col)
		# the replies (tier 2+)
		if tier >= 2:
			for i in 3:
				var r := reply_rect(i)
				var edge: Color = Palette.BUTTON_BORDER
				if _pause > 0.0 and _answer == i:
					edge = Palette.GOOD if _answer_q >= 0.75 else Palette.DANGER
				elif _your_turn:
					edge = Palette.HEARTH
				draw_rect(r, Palette.PANEL)
				draw_rect(r, edge, false, 3.0 if _your_turn or (_pause > 0.0 and _answer == i) else 2.0)
				_reply_icon(i, r.position + Vector2(22, r.size.y * 0.5), 1.0)
				draw_string(UI.font(600), r.position + Vector2(40, r.size.y * 0.5 + 5), String(TALK_REPLIES[i]), HORIZONTAL_ALIGNMENT_LEFT, r.size.x - 44.0, UI.px(13), INK)
		if playing:
			if _your_turn:
				_time_bar(_gap / maxf(0.01, _gap_len))
			_caption("Your turn" if _your_turn else "Listening · %d of %d" % [mini(_line + 1, TALK_LINES), TALK_LINES])

	## A reply's picture: a laugh (a smiling face), comfort (a heart), soothing (an open hand).
	func _reply_icon(i: int, c: Vector2, k: float) -> void:
		match i:
			0:
				draw_circle(c, 12.0 * k, Color("f2c75c"))
				draw_rect(Rect2(c + Vector2(-5, -5) * k, Vector2(3, 3) * k), INK)
				draw_rect(Rect2(c + Vector2(3, -5) * k, Vector2(3, 3) * k), INK)
				draw_polyline(PackedVector2Array([c + Vector2(-6, 2) * k, c + Vector2(-3, 6) * k, c + Vector2(3, 6) * k, c + Vector2(6, 2) * k]), INK, 2.0)
			1:
				draw_circle(c + Vector2(-5, -3) * k, 6.0 * k, Color("c8463c"))
				draw_circle(c + Vector2(5, -3) * k, 6.0 * k, Color("c8463c"))
				draw_colored_polygon(PackedVector2Array([c + Vector2(-11, -1) * k, c + Vector2(11, -1) * k, c + Vector2(0, 11) * k]), Color("c8463c"))
			_:
				draw_rect(Rect2(c + Vector2(-8, -3) * k, Vector2(16, 14) * k), SKIN.darkened(0.05))
				for f in 4:
					draw_rect(Rect2(c + Vector2(-8 + f * 4.2, -12) * k, Vector2(3, 10) * k), SKIN.darkened(0.05))
				draw_rect(Rect2(c + Vector2(8, 0) * k, Vector2(4, 7) * k), SKIN.darkened(0.05))   # the thumb

	## A club coming in along `d`, its head `dist` from the middle.
	func _club(c: Vector2, d: Vector2, dist: float, tint: Color) -> void:
		var tip: Vector2 = c + d * dist
		var side_v := Vector2(-d.y, d.x)
		draw_colored_polygon(PackedVector2Array([tip - side_v * 9.0, tip + side_v * 9.0, tip + d * 46.0 + side_v * 5.0, tip + d * 46.0 - side_v * 5.0]), Color("75502f") * tint)
		draw_colored_polygon(PackedVector2Array([tip - side_v * 9.0, tip - side_v * 4.0, tip + d * 46.0 - side_v * 2.0, tip + d * 46.0 - side_v * 5.0]), Color("a9794a") * tint)
		draw_circle(tip, 10.0, Color("5e4026") * tint)
