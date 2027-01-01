extends Control
## 1.0 (inbetween_screens; the designer, 2026-12-23: "Before the tutorial dream, we need a few
## in-between screens that explain key points of how the game works. Maybe one screen per point...
## it can be a fullscreen sheet. Each point should, ideally, have a little animation demonstrating
## the point - not just text"): five full-screen pages, one point each: a heading, a small looping
## scene drawn in code, a few short sentences, and Next (Back from the second). They come between
## "Dream first" (view/dream_view.gd `offer`) and the dream's first night, so whoever is given the
## dream meets them, on a first start, in a trial, and for a later character who dreams too. The
## last page's button goes into the dream.
##  1. Needs drive everything: need bars drain, a figure walks to the stream to drink, then helps a
##     hungry neighbour (berries handed over, a heart), while far-off folk's needs rise and fall.
##  2. The world waits: a phone whose little world runs only while a thumb is on it; the thumb
##     lifts, the step under way finishes, and the scene, the sun, and the hourglass stand still.
##  3. Fights play out by themselves: you and a wolf trade blows with nobody's hand on them, a stance
##     card beside them lighting the line in play, a die tumbling at every blow.
##  4. No classes, no set story: a figure tries tool after tool, each skill's bar rising, under a
##     banner of what they live for that turns to another now and then.
##  5. One world, for good: joined lands laid out once, square by square; in the village a life
##     ends in a grave and the next one walks in, now and then to a fresh start in another land.
## 1.2 (dream_magic_page, dream_more_page): seven pages now. After needs, **magic and balance**: a figure
## casts, their need bars drop, and the grass about them browns in a ring that greens again slowly. Second
## to last, **finding out more**: the moon over the hut (help dreams), the Almanac's book, Help's page, and
## a thumb held on a button until its card opens. 1.2 (help_dreams): the same screen shows one page at a
## time after a night's sleep (`open_help`, HELP: the topic's words and the pictures its dream scene floats
## over a sleeper under the moon), its one button Wake.
## Ties and cost: the dream's offer opens it and its end calls DreamView.begin (no new state; nothing
## saved: closed half-way, the app just offers the dream again); the offer has already stopped time,
## and main's `_fight_auto` holds off while it is up. Drawn from TileArt's people, animals, huts,
## and terrain, the item and stat icons, and Palette, in season_card.gd's way (`_draw_scene` and a
## redraw a frame); made once on first use, and it draws only while visible.

signal finished

const Palette := preload("res://view/palette.gd")
const UI := preload("res://view/ui_theme.gd")
const SeasonFrame := preload("res://view/season_frame.gd")
const TileArt := preload("res://view/tile_art.gd")
const Pictures := preload("res://view/pictures.gd")

## The pages: the scene drawn, the heading, what it means, and a closing line (or "").
const PAGES := [
	{"scene": "needs", "title": "Needs drive everything",
		"body": "Everything here is driven by need: your own, those of the people you choose to spend time with, and those of everyone living across the world. Learning how each need is met is the key to doing better. Make friends, and they'll teach you what they know: skills, recipes, and spells.",
		"close": ""},
	{"scene": "magic", "title": "Magic needs balance",
		"body": "A spell is paid for at once from your own needs: tired, thirsty, or hungry, as the spell takes. It draws on the land around you too, and land that gives too much sours, so spells go awry and crops fail. Spread your casting out, and the land heals.",
		"close": ""},
	{"scene": "time", "title": "The world waits for you",
		"body": "Time only moves while you're doing something. If you're interrupted and put your phone down, whatever you were doing finishes, then the world stands still until you come back.",
		"close": ""},
	{"scene": "fight", "title": "Fights play out by themselves",
		"body": "You don't steer a fight. It plays out on its own, by the moves and answers you set out beforehand, called stances. Whether you win or lose comes down to how well you prepared, and luck.",
		"close": ""},
	{"scene": "free", "title": "No classes, no set story",
		"body": "There are no classes, and no story laid out for you. Learn whatever skills you can, choose a purpose in life, and change it later if you like.",
		"close": "The world is what you make of it."},
	{"scene": "more", "title": "Finding out more",
		"body": "Now and then, after a night's sleep, you'll dream of something you've just met: bands, trading, sickness, the gods, and more. The Almanac keeps everything you've come across, and Help says how things work. Hold a button to read more about it.",
		"close": "You can turn the dreams off in Settings."},
	{"scene": "world", "title": "One world, for good",
		"body": "Your world is made once, the first time you open the game on this phone. When your character dies, of old age, illness, or misfortune, your next one wakes in the same world. It is many lands joined together, across many regions: begin again in the same land to carry on your legacy, or in a new one for a fresh start.",
		"close": "Either way, the village will outlive you."},
]

## 1.2 (help_dreams): a page for each topic HelpDreams reads (sim/systems/help_dreams.gd), the "dream"
## scene with the topic's pictures ("stat:", or Pictures.of's keys) floating over the sleeper.
const HELP := {
	"wolves": {"title": "Wolves", "pics": ["animal:wolf", "stat:intent_aggressive", "item:spear"],
		"body": "Wolves come in autumn and winter, in packs, and hungry. They won't hunt you inside a village, beside a lit fire, or in company. Out in the woods alone, go armed, and go home before dark."},
	"sickness": {"title": "Sickness", "pics": ["stat:heal", "stat:warmth", "stat:food"],
		"body": "Cold, hunger, and the sick nearby all bring sickness on. A healer who sees to it in time can stop it; left alone, it can kill. Rest warm, fed, and in a bed."},
	"wounds": {"title": "Wounds", "pics": ["stat:hurt", "stat:heal", "stat:rest"],
		"body": "A hard blow can leave a wound that slows or weakens you. Seen to by a healer soon after, it mends cleanly; left too long, it sets as it is, and some never heal."},
	"bands": {"title": "Bands", "pics": ["stat:band", "stat:intent_aggressive", "stat:food"],
		"body": "When food runs short, people leave home and band together under the strongest of them. A hungry band camps out in the wilds and takes food from the villages near it. You can lead a band of your own, too."},
	"raids": {"title": "Raids", "pics": ["stat:intent_aggressive", "stat:pack", "stat:safety"],
		"body": "Hungry people take what they can't grow. Raiders come for the fullest stores, mostly by night, and turn back if they're seen. A watch, walls, and people who can fight keep a village's food its own."},
	"trading": {"title": "Trading", "pics": ["item:coin", "stat:esteem", "stat:pack"],
		"body": "What a thing is worth depends on who you ask: people give most for what they need now, and for what's scarce where they live. Buy where something is plentiful, and sell where it's wanted."},
	"magic": {"title": "A spell's price", "pics": ["spell:glimmer", "stat:rest", "stat:light"],
		"body": "Every spell is paid for from your needs and from the land where it is cast. Cast too much in one place and the land sours: spells go awry, crops fail, and worse. Tending the land heals it."},
	"farming": {"title": "Fields", "pics": ["item:barley", "stat:time", "stat:food"],
		"body": "A crop is sown in its season, tended while it grows, and harvested when it's ripe. A well tended field gives more seed back; frost and neglect can ruin it."},
	"animals": {"title": "Keeping animals", "pics": ["animal:goat", "item:milk", "item:hay"],
		"body": "Kept animals give milk, eggs, wool, and meat. They graze in the warm months, but in winter they eat from the stores: put hay and grain by, or they starve."},
	"gods": {"title": "The gods", "pics": ["stat:god_sower", "stat:god_mender", "stat:god_anvil"],
		"body": "The gods are forces of nature. Follow one and pray, and their favour grows; an offering helps. A god who favours you may answer a prayer, and each has things that anger them."},
	"ruins": {"title": "Ruins", "pics": ["structure:ruin", "item:coin", "stat:hurt"],
		"body": "Old ruins hold what their builders left: coin, good gear, writings, and sometimes things best left alone. Each ruin has only so much to give."},
	"water": {"title": "On the water", "pics": ["structure:raft", "stat:range", "stat:realm"],
		"body": "A boat carries you over the water and a step up a bank, where it waits for the next. The rivers of every land join, so a boat can take you a long way."},
	# 1.3 (help_dream_find_goods ... help_dream_chores): the second twelve, met as sim/systems/help_dreams.gd says
	"find_goods": {"title": "Finding goods", "pics": ["stat:news", "item:linen", "item:coin"],
		"body": "Need linen, or salt, and don't know where to get it? On the News sheet, Trading has a search: write what you're after, and it lists the villages and traders you have word of that have it, how many they have, and what one costs there, cheapest first."},
	"needs_time": {"title": "Meeting needs", "pics": ["item:snare", "item:fish_trap", "structure:well"],
		"body": "Some ways of meeting a need take far less of your time than others. Spending your days hunting and fishing? Set snares and fish traps, come back for the catch, and spend the time between learning new skills. Walking to the river every time you're thirsty? Learn to build a well."},
	"change_life": {"title": "Change your life", "pics": ["stat:mood", "stat:newcomer", "stat:realm"],
		"body": "Not happy with how your life is going? Change it. You don't need a new character: ask to live in another village, or walk on into the next land and start afresh there. New neighbours, new work, and a new purpose may suit you better."},
	"own_village": {"title": "Join a village, or make your own", "pics": ["structure:lean_to", "stat:people", "stat:belonging"],
		"body": "If no village suits you, start one. A roof of your own at the spot, a tent, a lean-to, or a hut, and food in a store there are the start; once the place has drawn enough, you're asked whether to make it a village. Ask people who think well of you to come and live there, and as it grows it draws more people in."},
	"waterways": {"title": "Waterways", "pics": ["structure:raft", "item:handcart", "stat:pace"],
		"body": "On foot, a laden handcart or a full sumpter pack slows you down. A raft, a coracle, or a longship goes at the same pace however much it carries, so a heavy load goes best by water."},
	"carrying": {"title": "Carrying more", "pics": ["item:pikau", "item:sumpter_pack", "item:handcart"],
		"body": "A pikau pack, sewn from rabbit pelts, carries half as much again as your back, and a sumpter pack twice as much; neither slows you much. A handcart carries four times as much, but the fuller it is, the slower you go, down to half your pace. Only the best of them counts. In a fight, it is let go and left on a pile where you stood, with whatever you couldn't carry without it."},
	"stances": {"title": "Stances and formations", "pics": ["stat:stance", "stat:intent_protect", "stat:band"],
		"body": "A stance is how you fight: an intent, such as going in hard, holding your ground, guarding others, or fleeing, and a way of fighting: hand to hand, shooting, or magic. Set it before a fight, and the fight plays out by it. Leading a band, you also choose its formation: where each of them stands about you, by their own stance, those who hold their ground in front, shooters and casters behind them, and the weak at the back."},
	"exploring": {"title": "Exploring", "pics": ["structure:tent", "structure:ruin", "stat:range"],
		"body": "A tent lets you sleep anywhere: pitch it on open ground for a bed out of the wind and rain, and strike it to carry it on. Far from the villages stand old sites and ruins, holding coin, gear, seed, writings, the plans for buildings you can't learn otherwise, and danger. People talk of the sites near them, so ask what's new before you set out."},
	"companions": {"title": "Animal companions", "pics": ["animal:dog", "animal:cat", "stat:mice"],
		"body": "Now and then a stray dog turns up in the meadows, wary as a deer. Toss it meat or fish, again and again, and it comes to trust you, then follows you, keeps at your heel, and goes for whatever is fighting you. A stray cat comes to a home whose stores draw mice: take it in, and it keeps the mice down. Both need feeding: a starving cat dies, and a starving dog goes its own way."},
	"oaksinging": {"title": "Oaksinging", "pics": ["structure:thornwall", "item:oaksung_longbow", "stat:music"],
		"body": "Oaksinging is a forest people's art, apart from magic: it sings wood, and it must be taught. An oaksinger sings a stump green again, a living tree into a bow or a glaive as good as forged ones, a thornwall up from a tree or a bush, and the trees aside for a forest path. Every song costs rest, and a little water, warmth, or food."},
	"paths": {"title": "Paths", "pics": ["path:stone_path", "stat:pace", "stat:time"],
		"body": "You walk faster on a path than over rough ground, and so does everyone else. Lay one where you stand, or lay a path as you walk, between the places you go most: home to the fields, the well, or the next village. In the woods the trees are cleared first, or an oaksinger sings them aside."},
	"chores": {"title": "Chores and projects", "pics": ["stat:do", "stat:people", "stat:tool"],
		"body": "Every household has chores: water, firewood, the fields, the animals, and a fire running low. Tap a hut for its chore board: it shows what wants doing and who is at it, and you can take any of it on as your own. Once the chores are done, a village works at a project: more food laid by, a new kind of building, another field, or wealth. Heading your own village, you choose it."},
	# 1.3 (help_dream_hardy): met the morning after the player first hardens to a need
	"hardy": {"title": "Adapt to Hard Times", "pics": ["stat:warmth", "stat:food", "stat:water"],
		"body": "Living rough toughens you. Spend a couple of hours a day a little cold, hungry, thirsty, or tired, and that need runs down more slowly, a little more each day: work out in the cold day after day, and your warmth falls slower than it did. Easy days let it wear off again. Tap a need to see whether you're hardened to it."},
	# 1.3 (social_information; the designer: "add an in-game help dream for social"): met the morning after
	# the player asks what's new, or sees through a tall tale
	"social": {"title": "Being good with people", "pics": ["stat:belonging", "stat:news", "stat:people"],
		"body": "The better your Social, the more you find out. A stranger you ask what's new tells you more, and people open up to you fully sooner. Chats bring you more news, and those about you mention things more often. You hear sooner of who teaches a craft, and a teacher takes you on more readily. Now and then you can tell a false rumour of a ruin or of ore for what it is, before you walk all that way. Chat with people and do them good turns, and it grows."},
	# 1.5 (help_dream_market; the designer: "so the stalls are only open on market day? Or are they open
	# all the time? We need a help dream on all of this"): met on first seeing a stall, or being told of a market
	"markets": {"title": "Markets", "pics": ["structure:market_stall", "item:coin", "stat:time"],
		"body": "A market stall stands every day, and people trade with you any day. Every fifth day is market day: carriers from the villages round about and traders from afar come for it, anyone there trades with anyone, and they ask a little less. Can't wait? Leave goods with whoever keeps the stall, and they sell them while you're away, for a share. Buy a thing where it's cheap, and sell it where it's dear. Villages that deal with each other often become trading partners, and ask less of one another's people."},
	# 1.3 (first_day; the designer: "a 'just started a new character' help dream... immediately before you
	# start in the village you picked... Only show once per new char, not in the help dream rotation"):
	# not one of HelpDreams.TOPICS, so never met by the morning's weighing; main._first_day shows it
	"first_day": {"title": "Your first day", "pics": ["stat:food", "stat:people", "stat:do"],
		"body": "See to your own needs first: food, water, warmth, and sleep. Then help the villagers with what they need, building and gathering food above all, and they'll think better of you for it. Talk to them to hear what they need, or tap one of their huts for its chore board. The flag marks your hut, but sleep wherever there's space."},
}

## 1.3 (first_day): the help pages shown once by the game itself, which the help dreams' setting doesn't
## turn off, so their page doesn't say it can be.
const ALWAYS := ["first_day"]
## 1.3 (help_dream_settings_note; the designer: "The mid-game help dreams show small text at the bottom:
## 'Tutorial dreams can be disabled in settings'"): under a help dream's Wake, never on the first pages.
const SETTINGS_NOTE := "Tutorial dreams can be disabled in settings"
const WAKE_WORDS := "Wake"

const NEXT_WORDS := "Next"
const LAST_WORDS := "Into the dream"
const BACK_WORDS := "Back"
const P := 3.0   # one art pixel on the screen: the folk and the land at three times their size

const SKY := [Color("8fd0f0"), Color("d9f0f7")]
const HILL := [Color("78b84a"), Color("5d9e3e")]
const INK := Color("3a2718")
const SKIN := Color("e0b48a")

var defs = null
var _page := 0
var _pages: Array = PAGES   # 1.2: the pages being shown (all of PAGES, or one help dream's)
var _last_words := LAST_WORDS
var _pics: Array = []       # 1.2: the help dream's pictures
var _t := 0.0
var _world_t := 0.0       # page five's own clock: its lands are laid out once, as it opens
var _done := Callable()
var _me: Texture2D = null  # the player's own figure
var _panel: PanelContainer
var _dots: Control
var _scene: Control
var _title: Label
var _body: Label
var _close: Label
var _scroll: ScrollContainer
var _back: Button
var _next: Button
var _note: Label   # 1.3: SETTINGS_NOTE, on a help dream
## For the checks: what the scene drew in its last frame (primitives) and a hash of where.
var drawn := 0
var sig := 0


func build(insets: Vector2) -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP   # nothing under it is touched: the map waits
	theme = UI.make()
	var bg := ColorRect.new()
	bg.color = Palette.BG
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(bg)
	var margin := MarginContainer.new()
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	margin.add_theme_constant_override("margin_left", 12)
	margin.add_theme_constant_override("margin_right", 12)
	margin.add_theme_constant_override("margin_top", int(14 + insets.x))
	margin.add_theme_constant_override("margin_bottom", int(14 + insets.y))
	add_child(margin)
	_panel = PanelContainer.new()
	margin.add_child(_panel)
	SeasonFrame.dress(_panel)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 10)
	_panel.add_child(box)
	_dots = Control.new()
	_dots.custom_minimum_size = Vector2(0, 14)
	_dots.draw.connect(_draw_dots)
	box.add_child(_dots)
	_title = UI.label("", 26, Palette.HEARTH)
	_title.add_theme_font_override("font", UI.font(700))
	_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(_title)
	_scene = Control.new()
	_scene.custom_minimum_size = Vector2(0, 330)
	_scene.clip_contents = true
	_scene.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_scene.draw.connect(_draw_scene)
	box.add_child(_scene)
	_scroll = ScrollContainer.new()
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	UI.steady_scroll(_scroll)
	_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	box.add_child(_scroll)
	var words := VBoxContainer.new()
	words.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	words.add_theme_constant_override("separation", 10)
	_scroll.add_child(words)
	_body = UI.label("", 17, Palette.TEXT)
	_body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	words.add_child(_body)
	_close = UI.label("", 17, Palette.GOOD)
	_close.add_theme_font_override("font", UI.font(700))
	_close.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	words.add_child(_close)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	box.add_child(row)
	_back = UI.button(BACK_WORDS, back)
	_back.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(_back)
	_next = UI.button(NEXT_WORDS, next)
	_next.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(_next)
	_note = UI.label(SETTINGS_NOTE, 13, Palette.MUTED)
	_note.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_note.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_note.visible = false
	box.add_child(_note)
	hide()


## The first page, with `done` called after the last. `me`: the player's own figure (or null).
func open(p_defs, me: Texture2D, done: Callable, pages: Array = PAGES, last_words := LAST_WORDS) -> void:
	defs = p_defs
	_me = me
	_done = done
	_pages = pages
	_last_words = last_words
	_world_t = 0.0
	show()
	go(0)


## 1.2 (help_dreams): one help dream's page (HELP[topic]), its button Wake, `done` after it.
func open_help(p_defs, me: Texture2D, topic: String, done: Callable) -> void:
	var h: Dictionary = HELP.get(topic, {})
	if h.is_empty():
		if done.is_valid():
			done.call()
		return
	_pics = h.get("pics", [])
	open(p_defs, me, done, [{"scene": "dream", "title": String(h.title), "body": String(h.body), "close": "", "topic": topic}], WAKE_WORDS)


## 1.3: the settings note's words while it shows ("" when hidden), for the checks.
func note_words() -> String:
	return _note.text if _note != null and _note.visible and visible else ""


## 1.2: the help dream on screen ("" for none).
func topic() -> String:
	return String(_pages[_page].get("topic", "")) if visible and not _pages.is_empty() else ""


static func count() -> int:
	return PAGES.size()


func page() -> int:
	return _page


func go(i: int) -> void:
	_page = clampi(i, 0, _pages.size() - 1)
	var p: Dictionary = _pages[_page]
	_title.text = String(p.title)
	_body.text = String(p.body)
	_close.text = String(p.close)
	_close.visible = String(p.close) != ""
	_back.visible = _page > 0
	_note.visible = String(p.get("topic", "")) != "" and not String(p.get("topic", "")) in ALWAYS   # 1.3: a help dream says it can be turned off
	_next.text = _last_words if _page == _pages.size() - 1 else NEXT_WORDS
	_t = 0.0
	if String(p.scene) == "world" and _world_t <= 0.0:
		_world_t = 0.001
	_scroll.scroll_vertical = 0
	_dots.queue_redraw()
	_scene.queue_redraw()


func next() -> void:
	if not visible:
		return
	if _page < _pages.size() - 1:
		go(_page + 1)
	else:
		finish()


func back() -> void:
	if visible and _page > 0:
		go(_page - 1)


## Out of the screens and on: into the dream.
func finish() -> void:
	if not visible:
		return
	hide()
	var then := _done
	_done = Callable()
	finished.emit()
	if then.is_valid():
		then.call()


func _process(delta: float) -> void:
	if visible:
		_t += delta
		if _world_t > 0.0:
			_world_t += delta
		_scene.queue_redraw()


# --- drawing ------------------------------------------------------------------------------------

func _draw_dots() -> void:
	var n := _pages.size()
	if n <= 1:
		return
	var w := 10.0
	var gap := 8.0
	var x0 := (_dots.size.x - (n * w + (n - 1) * gap)) / 2.0
	for i in n:
		var c: Color = Palette.HEARTH if i == _page else Palette.BORDER
		_dots.draw_rect(Rect2(x0 + i * (w + gap), 2, w, w), c)


## A rectangle snapped to the art's pixels; counted for the checks.
func _r(x: float, y: float, w: float, h: float, c: Color) -> void:
	if w <= 0.0 or h <= 0.0 or c.a <= 0.0:
		return
	_scene.draw_rect(Rect2(floorf(x), floorf(y), ceilf(w), ceilf(h)), c)
	drawn += 1
	sig = (sig * 31 + int(x) * 7 + int(y) * 13 + int(w)) & 0x7fffffff


## A texture at `x, y` (its top-left), `k` screen pixels an art pixel, mirrored when `flip`.
func _tex(tex: Texture2D, x: float, y: float, k := P, flip := false, tint := Color.WHITE) -> void:
	if tex == null:
		return
	var sz := tex.get_size() * k
	var at := Vector2(floorf(x), floorf(y))
	if flip:
		_scene.draw_texture_rect(tex, Rect2(at, Vector2(-sz.x, sz.y)), false, tint)   # (a negative width mirrors it in place)
	else:
		_scene.draw_texture_rect(tex, Rect2(at, sz), false, tint)
	drawn += 1
	sig = (sig * 31 + int(x) * 7 + int(y) * 13 + (1 if flip else 0)) & 0x7fffffff


## A texture as `_tex` draws it, but only the part between `x0` and `x1` on the screen.
func _clipped(tex: Texture2D, x: float, y: float, k: float, x0: float, x1: float) -> void:
	if tex == null:
		return
	var sz := tex.get_size()
	var a := clampf((x0 - x) / k, 0.0, sz.x)
	var b := clampf((x1 - x) / k, 0.0, sz.x)
	if b <= a:
		return
	_scene.draw_texture_rect_region(tex, Rect2(floorf(x + a * k), floorf(y), (b - a) * k, sz.y * k), Rect2(a, 0, b - a, sz.y))
	drawn += 1
	sig = (sig * 31 + int(x) * 7 + int(y) * 13) & 0x7fffffff


## A picture fitted into a square of `side`.
func _icon(tex: Texture2D, x: float, y: float, side: float, tint := Color.WHITE) -> void:
	if tex == null:
		return
	_scene.draw_texture_rect(tex, Rect2(floorf(x), floorf(y), side, side), false, tint)
	drawn += 1
	sig = (sig * 31 + int(x) * 7 + int(y) * 13) & 0x7fffffff


## A bar: its track, then the part filled (red when low, amber, else green).
func _bar(x: float, y: float, w: float, frac: float, h := 6.0) -> void:
	frac = clampf(frac, 0.0, 1.0)
	_r(x - 1, y - 1, w + 2, h + 2, INK)
	_r(x, y, w, h, Palette.PANEL_HI)
	var c: Color = Palette.DANGER if frac < 0.3 else (Palette.BUTTON if frac < 0.6 else Palette.GOOD)
	_r(x, y, w * frac, h, c)


func _sky(s: Vector2, ground_y: float, sky := SKY) -> void:
	var bands := 6
	for b in bands:
		_r(0, ground_y * b / bands, s.x, ground_y / bands + 1, sky[0].lerp(sky[1], float(b) / (bands - 1)))


## Ground from `y` down, in the land's own grass tiles.
func _ground(s: Vector2, y: float, terrain := "grass") -> void:
	var tex: Texture2D = TileArt.terrain_picture(defs, terrain) if defs != null else null
	var side := 16.0 * P
	if tex == null:
		_r(0, y, s.x, s.y - y, HILL[0])
		return
	var yy := y
	while yy < s.y:
		var xx := 0.0
		while xx < s.x:
			_scene.draw_texture_rect(tex, Rect2(xx, yy, side, side), false)
			drawn += 1
			xx += side
		yy += side


func _person(id: int) -> Texture2D:
	return TileArt.villager(id)


func _me_tex() -> Texture2D:
	return _me if _me != null else TileArt.villager(7)


func _stat(id: String) -> Texture2D:
	return Pictures.stat(id)


func _item(id: String) -> Texture2D:
	return UI.icon(defs, id) if defs != null and defs.has("items", id) else null


static func _ease(a: float) -> float:
	a = clampf(a, 0.0, 1.0)
	return a * a * (3.0 - 2.0 * a)


## Where a walker is at `ph`, going from `a` (at t0) to `b` (at t1).
static func _walk(ph: float, t0: float, t1: float, a: float, b: float) -> float:
	return lerpf(a, b, clampf((ph - t0) / maxf(0.001, t1 - t0), 0.0, 1.0))


func _draw_scene() -> void:
	drawn = 0
	sig = 0
	var s := _scene.size
	if s.x <= 0.0 or s.y <= 0.0:
		return
	match String(_pages[_page].scene):
		"needs":
			_scene_needs(s)
		"magic":
			_scene_magic(s)
		"more":
			_scene_more(s)
		"dream":
			_scene_dream(s)
		"time":
			_scene_time(s)
		"fight":
			_scene_fight(s)
		"free":
			_scene_free(s)
		"world":
			_scene_world(s)
	SeasonFrame.paint(_scene, s, false, SeasonFrame.season)


# 1. Needs: drink at the stream, then help a hungry neighbour; far-off folk's needs come and go.
func _scene_needs(s: Vector2) -> void:
	var gy := floorf(s.y * 0.5 / P) * P
	_sky(s, gy)
	# a far hill with folk on it, each with a little bar that rises and falls
	var hill_y := gy - 24.0
	_r(0, hill_y, s.x, gy - hill_y, HILL[1].lightened(0.15))
	for i in 5:
		var fx := s.x * (0.08 + 0.2 * i)
		_tex(_person(30 + i), fx, hill_y - 14.0, 1.0)
		var need := 0.5 + 0.45 * sin(_t * (0.7 + 0.13 * i) + i * 1.7)
		_bar(fx, hill_y - 20.0, 16.0, need, 2.0)
	_ground(s, gy)
	# the stream down the right-hand side, with glints
	var sx := s.x - 16.0 * P * 1.5
	var water: Texture2D = TileArt.terrain_picture(defs, "stream") if defs != null else null
	var yy := gy
	while yy < s.y:
		if water != null:
			_scene.draw_texture_rect(water, Rect2(sx, yy, 16.0 * P, 16.0 * P), false)
			_scene.draw_texture_rect(water, Rect2(sx + 16.0 * P, yy, 16.0 * P, 16.0 * P), false)
			drawn += 2
		else:
			_r(sx, yy, s.x - sx, 16.0 * P, Palette.COLD)
		yy += 16.0 * P
	for k in 4:
		var gx := sx + fmod(k * 37.0 + _t * 10.0, s.x - sx)
		var gyy := gy + fmod(k * 53.0 + _t * 22.0, s.y - gy)
		_r(gx, gyy, P * 2, P, Color(1, 1, 1, 0.7))
	# the hut on the left
	if defs != null and defs.has("structures", "hut"):
		_tex(TileArt.structure(defs.get_def("structures", "hut")), 4.0, gy - 22.0, 2.0)
	var ph := fmod(_t, 10.0)
	var feet := gy + 40.0
	var home_x := s.x * 0.26
	var by_water := sx - 16.0 * P + 6.0
	var by_friend := s.x * 0.43
	var friend_x := s.x * 0.58
	var x := home_x
	var moving := false
	if ph < 3.0:
		x = home_x
	elif ph < 4.6:
		x = _walk(ph, 3.0, 4.6, home_x, by_water)
		moving = true
	elif ph < 5.6:
		x = by_water
	elif ph < 7.0:
		x = _walk(ph, 5.6, 7.0, by_water, by_friend)
		moving = true
	elif ph < 8.6:
		x = by_friend
	else:
		x = _walk(ph, 8.6, 10.0, by_friend, home_x)
		moving = true
	var face_left := (ph >= 5.6 and ph < 7.0) or ph >= 8.6
	var bob := -P if moving and int(_t * 6.0) % 2 == 0 else 0.0
	var drink := P * 2 if ph >= 4.6 and ph < 5.6 and int(_t * 4.0) % 2 == 0 else 0.0
	_tex(_me_tex(), x, feet - 16.0 * P + bob + drink, P, face_left)
	# their neighbour, hungry until helped
	var fed := _ease((ph - 7.2) / 1.0)
	_tex(_person(12), friend_x, feet - 16.0 * P, P, true)
	var f_food := lerpf(0.15, 0.9, fed) if ph < 9.6 else 0.9
	if ph < 0.5:
		f_food = lerpf(0.9, 0.15, ph / 0.5)
	_icon(_stat("food"), friend_x + 6.0, feet - 16.0 * P - 24.0, 14.0)
	_bar(friend_x + 22.0, feet - 16.0 * P - 20.0, 22.0, f_food, 5.0)
	# berries handed over, then a heart between them
	if ph >= 7.0 and ph < 8.2:
		var a := _ease((ph - 7.0) / 1.0)
		var bx := lerpf(by_friend + 30.0, friend_x + 10.0, a)
		var byy := feet - 30.0 - sin(a * PI) * 26.0
		_icon(_item("berries"), bx, byy, 20.0)
	if ph >= 8.2 and ph < 9.8:
		var up := (ph - 8.2) / 1.6
		_icon(_stat("belonging"), (by_friend + friend_x) / 2.0 + 14.0, feet - 16.0 * P - 10.0 - up * 34.0, 20.0, Color(1, 1, 1, 1.0 - up * 0.8))
	# your own needs, top left, the way the bar at the top of the screen shows them
	var water_need := 0.0
	if ph < 4.6:
		water_need = lerpf(0.75, 0.22, clampf(ph / 4.6, 0.0, 1.0))
	elif ph < 5.6:
		water_need = lerpf(0.22, 1.0, (ph - 4.6) / 1.0)
	else:
		water_need = lerpf(1.0, 0.75, (ph - 5.6) / 4.4)
	var needs := [["food", 0.82 - ph * 0.02], ["water", water_need], ["rest", 0.64 - ph * 0.01]]
	_r(6, 6, 104, 62, Color(Palette.PANEL, 0.9))
	for i in needs.size():
		_icon(_stat(String(needs[i][0])), 10, 10 + i * 19, 16.0)
		_bar(32, 15 + i * 19, 70, float(needs[i][1]), 6.0)


# 2. Time waits: the phone's little world runs only while a thumb is on it.
func _scene_time(s: Vector2) -> void:
	_r(0, 0, s.x, s.y, Color("5a3c22"))   # a wooden table
	for k in 6:
		_r(0, s.y * (0.12 + 0.17 * k), s.x, P, Color("4a3020"))
	var ph := fmod(_t, 10.0)
	var loops := floorf(_t / 10.0)
	var run := clampf(ph - 1.0, 0.0, 4.6)    # touched from 1 to 5; the step under way lands by 5.6
	var gt := loops * 4.6 + run
	var running := ph >= 1.0 and ph < 5.6
	# the phone
	var pw := 132.0
	var phh := 234.0
	var px := floorf(s.x * 0.42 - pw / 2.0)
	var py := floorf((s.y - phh) / 2.0)
	_r(px - 3, py - 3, pw + 6, phh + 6, Color("1c1a1a"))
	_r(px, py, pw, phh, Color("2b2a2a"))
	var sx := px + 8.0
	var sy := py + 18.0
	var sw := pw - 16.0
	var sh := phh - 36.0
	var gy := sy + sh * 0.56
	for b in 5:
		_r(sx, sy + (gy - sy) * b / 5.0, sw, (gy - sy) / 5.0 + 1, SKY[0].lerp(SKY[1], b / 4.0))
	# the sun crosses its sky only while the world runs
	var sun_a := fmod(gt * 0.12, 1.0)
	var sun := Vector2(sx + 8.0 + (sw - 26.0) * sun_a, sy + 14.0 + (1.0 - sin(sun_a * PI)) * 30.0)
	_r(sun.x, sun.y, 12, 12, Color("fff3b0"))
	_r(sx, gy, sw, sy + sh - gy, HILL[0])
	_r(sx, gy, sw, P, HILL[1])
	for k in 3:
		var tx := sx + 14.0 + k * 38.0
		_r(tx, gy - 20.0, 4, 20, Color("6b4a2e"))
		_r(tx - 8, gy - 34.0, 20, 16, Color("4c8a36"))
	# the walker steps tile by tile, and wraps round the little screen
	var step := 16.0 * 2.0
	var tiles := floorf(gt * 1.5)
	var within := (gt * 1.5) - tiles
	var wx := fmod((tiles + _ease(within * 1.6)) * step, sw + step) - step
	var bob := -2.0 if running and within < 0.6 and int(_t * 6.0) % 2 == 0 else 0.0
	var fig_y := gy + 8.0
	_clipped(_me_tex(), sx + wx, fig_y + bob, 2.0, sx, sx + sw)   # (cut at the screen's edges as it wraps)
	_r(px + pw / 2.0 - 12.0, py + 6.0, 24.0, 4.0, Color("444040"))
	# stood still: the pause mark blinks
	if not running and int(_t * 2.0) % 2 == 0:
		var cx := sx + sw / 2.0
		var cy := sy + (gy - sy) / 2.0
		_r(cx - 16, cy - 16, 32, 32, Color(0, 0, 0, 0.35))
		_r(cx - 9, cy - 10, 6, 20, Palette.PAD_ARROW)
		_r(cx + 3, cy - 10, 6, 20, Palette.PAD_ARROW)
	# the hourglass: sand runs only while the world does
	var hx := px + pw + 26.0
	var hy := py + 50.0
	var frac := fmod(gt / 9.0, 1.0)
	_r(hx, hy, 48, 6, Color("8a5a30"))
	_r(hx, hy + 106, 48, 6, Color("8a5a30"))
	_r(hx + 4, hy + 6, 4, 100, Color("8a5a30"))
	_r(hx + 40, hy + 6, 4, 100, Color("8a5a30"))
	for r in 8:   # the glass: wide at the ends, narrow in the middle
		var half := 16.0 - r * 2.0
		_r(hx + 24 - half, hy + 6 + r * 6, half * 2, 6, Color(0.85, 0.95, 1.0, 0.35))
		_r(hx + 24 - half, hy + 100 - r * 6, half * 2, 6, Color(0.85, 0.95, 1.0, 0.35))
	var top := 1.0 - frac
	for r in 8:
		var half := 16.0 - r * 2.0
		if r >= 8 - int(ceilf(top * 8.0)):
			_r(hx + 24 - half + 2, hy + 6 + r * 6, half * 2 - 4, 6, Color("e3b23c"))
		if r < int(ceilf(frac * 8.0)):
			_r(hx + 24 - half + 2, hy + 100 - r * 6, half * 2 - 4, 6, Color("e3b23c"))
	if running:
		_r(hx + 23, hy + 54, 2, 44, Color("e3b23c"))
	# the thumb: in, on the phone, then lifted away
	var off_y := s.y + 10.0
	var touch_y := sy + sh * 0.72
	var ty := off_y
	if ph < 1.0:
		ty = lerpf(off_y, touch_y, _ease(ph))
	elif ph < 5.0:
		ty = touch_y
	elif ph < 6.0:
		ty = lerpf(touch_y, off_y, _ease(ph - 5.0))
	var tx2 := px + pw * 0.62
	if ty < s.y:
		_r(tx2, ty, 34, 150, SKIN)
		_r(tx2 - 3, ty + 12, 3, 140, SKIN.darkened(0.12))
		_r(tx2 + 6, ty + 4, 22, 18, SKIN.lightened(0.25))
	if ph >= 1.0 and ph < 5.0:
		var ring := fmod(ph * 1.2, 1.0) * 14.0
		_r(tx2 + 17 - ring, touch_y - 4 - ring * 0.3, ring * 2, 2, Color(1, 1, 1, 0.6 * (1.0 - ring / 14.0)))


# 3. A fight plays itself: blows traded by their stances, a die at every blow.
func _scene_fight(s: Vector2) -> void:
	var gy := floorf(s.y * 0.42 / P) * P
	_sky(s, gy)
	_ground(s, gy, "meadow")
	var ph := fmod(_t, 9.0)
	var feet := gy + 78.0
	var me_x := s.x * 0.06
	var foe_x := s.x * 0.32
	var blows := 7
	var hp_me := 1.0
	var hp_foe := 1.0
	var lunge_me := 0.0
	var lunge_foe := 0.0
	var hit_me := false
	var hit_foe := false
	var roll := 0
	for k in blows:
		var at := 0.6 + 0.9 * k
		if ph < at:
			break
		var into := ph - at
		roll = (k * 7 + 3) % 20 + 1
		if k % 2 == 0:
			hp_foe -= 0.22
			if into < 0.3:
				lunge_me = sin(into / 0.3 * PI) * 12.0
				hit_foe = into > 0.1
				roll = int(_t * 20.0) % 20 + 1 if into < 0.15 else roll
		else:
			hp_me -= 0.2
			if into < 0.3:
				lunge_foe = sin(into / 0.3 * PI) * 12.0
				hit_me = into > 0.1
				roll = int(_t * 20.0) % 20 + 1 if into < 0.15 else roll
	var fled := ph > 7.0
	var run := clampf((ph - 7.0) / 1.4, 0.0, 1.0)
	var guarded := hp_me < 0.6
	_tex(_me_tex(), me_x + lunge_me, feet - 16.0 * P, P, false, Color(1, 0.5, 0.5) if hit_me else Color.WHITE)
	_icon(_item("spear"), me_x + 30.0 + lunge_me, feet - 40.0, 24.0)
	if guarded:
		_icon(_item("shield"), me_x + 26.0 + lunge_me, feet - 26.0, 18.0)
	var wolf: Texture2D = null
	if defs != null and defs.has("animals", "wolf"):
		var wd: Dictionary = defs.get_def("animals", "wolf")
		wolf = TileArt.animal(wd, Color(String(wd.get("colour", "#888888"))))
	var wx := foe_x - lunge_foe + run * (s.x * 0.5)
	if run < 1.0:
		_tex(wolf, wx, feet - 16.0 * P, P, not fled, Color(1, 0.5, 0.5) if hit_foe else Color.WHITE)
	if hit_foe:
		_r(foe_x + 6, feet - 30, 6, 6, Palette.ON_MAP_DANGER)
		_r(foe_x + 14, feet - 38, 4, 4, Palette.ON_MAP_DANGER)
	if hit_me:
		_r(me_x + 36, feet - 34, 6, 6, Palette.ON_MAP_DANGER)
	_bar(me_x + 4, feet - 16.0 * P - 12.0, 40.0, hp_me, 5.0)
	if run < 1.0:
		_bar(wx + 4, feet - 16.0 * P - 12.0, 40.0, maxf(0.0, hp_foe), 5.0)
	# the die: it tumbles at each blow, then shows what it came up
	var dx := s.x * 0.24
	var dy := 10.0
	_r(dx - 1, dy - 1, 30, 30, INK)
	_r(dx, dy, 28, 28, Palette.PAD_ARROW)
	var pips := [[], [[14, 14]], [[7, 7], [21, 21]], [[7, 7], [14, 14], [21, 21]], [[7, 7], [21, 7], [7, 21], [21, 21]],
		[[7, 7], [21, 7], [14, 14], [7, 21], [21, 21]], [[7, 7], [21, 7], [7, 14], [21, 14], [7, 21], [21, 21]]]
	var face: Array = pips[(roll % 6) + 1] if roll > 0 else pips[1]
	for p in face:
		_r(dx + float(p[0]) - 2, dy + float(p[1]) - 2, 4, 4, INK)
	# the stance card beside them: the line in play lights up
	var cx := s.x * 0.6
	var cw := s.x - cx - 8.0
	var cy := 12.0
	var row_h := 44.0
	_r(cx - 2, cy - 2, cw + 4, 30 + row_h * 3 + 14, Palette.BUTTON_BORDER)
	_r(cx, cy, cw, 30 + row_h * 3 + 10, Palette.PANEL)
	_icon(_stat("stance"), cx + 6, cy + 4, 22.0)
	_r(cx + 34, cy + 10, cw - 46, 4, Palette.MUTED)
	var rows := [["intent_aggressive", "spear"], ["intent_defensive", "shield"], ["intent_flee", ""]]
	var live := 0 if not guarded else 1
	if fled:
		live = -1
	for i in rows.size():
		var ry := cy + 32 + i * row_h
		if i == live:
			var glow := 0.55 + 0.45 * sin(_t * 6.0)
			_r(cx + 3, ry - 2, cw - 6, row_h - 4, Color(Palette.PROGRESS, 0.25 + 0.2 * glow))
			_r(cx + 3, ry - 2, cw - 6, 2, Palette.PROGRESS)
			_r(cx + 3, ry + row_h - 8, cw - 6, 2, Palette.PROGRESS)
		_icon(_stat(String(rows[i][0])), cx + 8, ry + 4, 28.0)
		if String(rows[i][1]) != "":
			_icon(_item(String(rows[i][1])), cx + 42, ry + 6, 24.0)
		_r(cx + 72, ry + 10, cw - 84, 3, Palette.MUTED)
		_r(cx + 72, ry + 20, (cw - 84) * 0.6, 3, Palette.BORDER)
	# the wolf turned tail: the day is won
	if fled and run >= 1.0:
		_icon(_stat("esteem"), me_x + 14, feet - 16.0 * P - 40.0 - (ph - 8.4) * 20.0, 20.0)


# 4. No classes: tool after tool tried, skills rising, and a banner of what they live for.
func _scene_free(s: Vector2) -> void:
	var gy := floorf(s.y * 0.62 / P) * P
	_sky(s, gy)
	_ground(s, gy)
	var feet := gy + 40.0
	var cx := s.x * 0.5 - 8.0 * P
	var tools := ["axe", "hammer", "sickle", "bow", "ink", "pickaxe"]
	var slot := 2.0
	var ph := fmod(_t, slot * tools.size())
	var on := int(ph / slot) % tools.size()
	var into := fmod(ph, slot)
	var arc_y := gy - 66.0
	var hand := Vector2(cx + 34.0, feet - 30.0)
	for i in tools.size():
		var a := (float(i) + 0.5) / tools.size()
		var home := Vector2(s.x * (0.08 + 0.84 * a) - 12.0, arc_y + absf(a - 0.5) * 60.0 - 30.0)
		var at := home
		if i == on:
			var go_in := _ease(into / 0.4)
			var go_out := _ease((into - 1.6) / 0.4)
			at = home.lerp(hand, go_in).lerp(home, go_out)
		_icon(_item(String(tools[i])), at.x, at.y, 24.0)
		# what's been learned: each skill's bar grows as it's tried, a little a time
		var tries := fmod(floorf(_t / (slot * tools.size())), 5.0)   # (five rounds, then begun again)
		var lv := clampf(0.1 + 0.16 * tries + (0.16 * _ease((into - 0.4) / 1.2) if i == on else 0.0) + (0.16 if i < on else 0.0), 0.0, 1.0)
		_bar(home.x, home.y + 28.0, 24.0, lv, 3.0)
	var working := into > 0.4 and into < 1.6
	var bob := -P if working and int(_t * 5.0) % 2 == 0 else 0.0
	_tex(_me_tex(), cx, feet - 16.0 * P + bob, P)
	if working and int(_t * 5.0) % 2 == 0:
		_r(hand.x + 22, hand.y + 4, 4, 4, Color("fff3b0"))
		_r(hand.x + 26, hand.y - 2, 3, 3, Color("fff3b0"))
	# the banner of what they live for: it turns to another now and then
	var aims := ["farming", "smithing", "magic", "hunting"]
	var span := 5.0
	var which := int(_t / span) % aims.size()
	var turn := fmod(_t, span)
	var wide := 1.0
	if turn < 0.3:
		wide = turn / 0.3
	elif turn > span - 0.3:
		wide = (span - turn) / 0.3
	var bx := s.x * 0.5
	var by := 8.0
	var bw := 120.0 * wide
	_r(bx - 64, by, 4, 54, Color("6b4a2e"))   # the pole
	_r(bx - 60, by + 2, bw, 40, Palette.HEARTH)
	_r(bx - 60, by + 42, bw * 0.45, 8, Palette.HEARTH)   # the swallowtail
	_r(bx - 60 + bw * 0.55, by + 42, bw * 0.45, 8, Palette.HEARTH)
	_r(bx - 60, by + 2, bw, 3, Palette.HEARTH.lightened(0.2))
	if wide > 0.6:
		_icon(_stat("purpose"), bx - 54, by + 8, 28.0)
		_icon(Pictures.skill(defs, String(aims[which])) if defs != null else null, bx - 54 + 50.0 * wide, by + 8, 28.0)


# 5. One world: joined lands, laid out once; in the village one life follows another.
func _scene_world(s: Vector2) -> void:
	_r(0, 0, s.x, s.y, Color("2f5a78"))   # the sea round the lands
	for k in 6:
		var wx := fmod(k * 71.0 + _t * 6.0, s.x)
		_r(wx, 14.0 + k * 44.0, 10, 2, Color(1, 1, 1, 0.25))
	var cols := 5
	var rows := 3
	var gap := 6.0
	var side := floorf(minf((s.x - 16.0 - gap * (cols - 1)) / cols, (s.y - 16.0 - gap * (rows - 1)) / rows))
	var x0 := floorf((s.x - (side * cols + gap * (cols - 1))) / 2.0)
	var y0 := floorf((s.y - (side * rows + gap * (rows - 1))) / 2.0)
	var lands := ["forest", "grass", "meadow", "rock", "forest", "meadow", "forest", "grass", "grass", "rock", "grass", "meadow", "forest", "meadow", "grass"]
	var snow := [3, 4, 9]
	var sand := [10, 14]
	var village := 7
	var far := 4
	# the lands appear one by one, once, as the page first opens
	var order := [7, 6, 8, 2, 12, 1, 3, 11, 13, 5, 9, 0, 4, 10, 14]
	var reveal := _world_t / 0.15
	for i in cols * rows:
		var shown := order.find(i)
		var a := clampf(reveal - shown, 0.0, 1.0)
		if a <= 0.0:
			continue
		var lx := x0 + (i % cols) * (side + gap)
		var ly := y0 + (i / cols) * (side + gap)
		var tex: Texture2D = TileArt.terrain_picture(defs, String(lands[i])) if defs != null else null
		if tex != null:
			_scene.draw_texture_rect(tex, Rect2(lx, ly, side, side), false, Color(1, 1, 1, a))
			drawn += 1
		else:
			_r(lx, ly, side, side, Color(HILL[0], a))
		if i in snow:
			_r(lx, ly, side, side, Color(1, 1, 1, 0.55 * a))
		if i in sand:
			_r(lx, ly, side, side, Color(0.95, 0.85, 0.55, 0.5 * a))
		_r(lx, ly, side, 2, Color(0, 0, 0, 0.25 * a))
		# the roads that join one land to the next
		if i % cols < cols - 1:
			_r(lx + side, ly + side / 2.0 - 2.0, gap, 4, Color(Color("b98a55"), a))
		if i / cols < rows - 1:
			_r(lx + side / 2.0 - 2.0, ly + side, 4, gap, Color(Color("b98a55"), a))
	if reveal < order.size():
		return
	# one life follows another; now and then the next begins afresh in another land
	var life := 7.0
	var lt := maxf(0.0, _world_t - order.size() * 0.15 - 0.5)
	var gen := int(lt / life)
	var ph := fmod(lt, life)
	var vx := x0 + (village % cols) * (side + gap)
	var vy := y0 + (village / cols) * (side + gap)
	var fx := x0 + (far % cols) * (side + gap)
	var fy := y0 + (far / cols) * (side + gap)
	var hut: Texture2D = TileArt.structure(defs.get_def("structures", "hut")) if defs != null and defs.has("structures", "hut") else null
	var huts := mini(3, 1 + gen / 2)   # the village grows on, whoever lives
	for h in huts:
		_tex(hut, vx + 2.0 + h * (side * 0.3), vy + 2.0 + (h % 2) * 8.0, side / 48.0 * 0.5)
	for k in 3:   # its hearth's smoke
		var p := fmod(_t * 0.3 + k * 0.33, 1.0)
		_r(vx + side * 0.2 + sin(p * 5.0 + k) * 2.0, vy - p * 16.0, 3 + p * 3, 3 + p * 3, Color(0.95, 0.94, 0.9, 0.6 * (1.0 - p)))
	var away := gen % 3 == 2   # this life: a fresh start in another land
	var here_graves := 0
	var far_graves := 0
	for g in gen:
		if g % 3 == 2:
			far_graves += 1
		else:
			here_graves += 1
	var grave: Texture2D = TileArt.structure(defs.get_def("structures", "grave_marker")) if defs != null and defs.has("structures", "grave_marker") else null
	var shown_here := here_graves + (1 if not away and ph > 5.4 else 0)
	for k in mini(shown_here, 6):
		_tex(grave, vx + 4.0 + (k % 3) * 12.0, vy + side - 18.0 - (k / 3) * 10.0, 0.75)
	var tent: Texture2D = TileArt.structure(defs.get_def("structures", "tent")) if defs != null and defs.has("structures", "tent") else null
	if far_graves > 0 or away:
		_tex(tent, fx + side * 0.4, fy + side * 0.25, 1.5)
	var shown_far := far_graves + (1 if away and ph > 5.4 else 0)
	for k in mini(shown_far, 3):
		_tex(grave, fx + 4.0 + k * 12.0, fy + side - 18.0, 0.75)
	# the one alive now: walks in along the road, lives, grows old, and is gone
	var tex: Texture2D = _person(200 + gen) if ph < 3.4 else TileArt.villager(200 + gen, {}, true)
	var end_x := (fx if away else vx) + side * 0.55
	var end_y := (fy if away else vy) + side * 0.45
	var from := Vector2(end_x - side - gap, end_y) if not away else Vector2(fx + side * 0.55, fy + side + gap)
	var walk := _ease(ph / 1.4)
	var at := from.lerp(Vector2(end_x, end_y), walk)
	if ph > 1.4 and ph < 5.0:
		at.x += sin(ph * 2.0) * 6.0
	var fade := 1.0 - clampf((ph - 4.8) / 0.6, 0.0, 1.0)
	if fade > 0.0:
		_tex(tex, at.x - 8.0, at.y - 10.0, 1.25, false, Color(1, 1, 1, fade))
	# the village, marked: it goes on
	var pulse := 0.5 + 0.5 * sin(_t * 3.0)
	_r(vx - 2, vy - 2, side + 4, 2, Color(Palette.BELL, pulse))
	_r(vx - 2, vy + side, side + 4, 2, Color(Palette.BELL, pulse))
	_r(vx - 2, vy, 2, side, Color(Palette.BELL, pulse))
	_r(vx + side, vy, 2, side, Color(Palette.BELL, pulse))


# --- 1.2 -----------------------------------------------------------------------------------------

## A disc, counted for the checks.
func _c(x: float, y: float, r: float, c: Color) -> void:
	if r <= 0.0 or c.a <= 0.0:
		return
	_scene.draw_circle(Vector2(x, y), r, c)
	drawn += 1
	sig = (sig * 31 + int(x) * 7 + int(y) * 13 + int(r)) & 0x7fffffff


## A picture by key: "stat:<id>", "spell:<id>", or Pictures.of's ("item:", "animal:", "structure:").
func _pic(key: String) -> Texture2D:
	var kind := key.get_slice(":", 0)
	var id := key.get_slice(":", 1)
	if kind == "stat":
		return Pictures.stat(id)
	if defs == null:
		return null
	if kind == "spell":
		return Pictures.spell(defs, id) if defs.has("spells", id) else null
	return Pictures.of(defs, key)


# 1.2 (dream_magic_page): a spell cast; the caster's needs drop, and the land about them browns in a
# ring that slowly greens again.
func _scene_magic(s: Vector2) -> void:
	var gy := floorf(s.y * 0.38 / P) * P
	_sky(s, gy)
	_ground(s, gy, "meadow")
	var ph := fmod(_t, 12.0)
	var cx := s.x * 0.5
	var feet := gy + (s.y - gy) * 0.55
	# the land drawn on: a ring of sour ground that spreads as the spell is paid, then heals
	var sour := 0.0
	if ph >= 2.4 and ph < 4.4:
		sour = _ease((ph - 2.4) / 2.0)
	elif ph >= 4.4:
		sour = 1.0 - _ease((ph - 4.4) / 7.0)
	var side := 16.0 * P
	var cols := int(ceilf(s.x / side))
	var rows := int(ceilf((s.y - gy) / side))
	for ry in rows:
		for rx in cols:
			var tx := rx * side
			var ty := gy + ry * side
			var d := Vector2(tx + side / 2.0 - cx, (ty + side / 2.0 - feet) * 1.6).length() / (side * 3.2)
			var a := clampf(sour * (1.25 - d), 0.0, 0.6)
			_r(tx, ty, side, side, Color(0.45, 0.33, 0.18, a))
	# the caster, and the spell going out of them
	var casting := ph >= 2.0 and ph < 3.2
	_tex(_me_tex(), cx - 8.0 * P, feet - 16.0 * P, P)
	for k in 4:   # the motes of the art about them, always drifting up
		var p := fmod(_t * 0.5 + k * 0.25, 1.0)
		_r(cx - 20.0 + k * 13.0 + sin(_t * 2.0 + k) * 4.0, feet - 10.0 - p * 60.0, P, P, Color(Palette.CASTER.lightened(0.4), 1.0 - p))
	if casting:
		var k := (ph - 2.0) / 1.2
		for i in 3:
			var r := (k * 60.0 + i * 18.0)
			_c(cx, feet - 8.0 * P, r, Color(Palette.CASTER, maxf(0.0, 0.45 - k * 0.4 - i * 0.1)))
		_icon(_pic("spell:glimmer"), cx - 12.0, feet - 16.0 * P - 30.0 - k * 50.0, 24.0, Color(1, 1, 1, 1.0 - k * 0.5))
	# their needs, paid at the cast and coming back slowly
	var paid := 0.0
	if ph >= 2.2:
		paid = _ease((ph - 2.2) / 0.6) * (1.0 - clampf((ph - 4.0) / 8.0, 0.0, 0.7))
	var needs := [["rest", 0.86 - 0.5 * paid], ["water", 0.78 - 0.3 * paid], ["food", 0.8 - 0.1 * paid]]
	_r(6, 6, 104, 62, Color(Palette.PANEL, 0.9))
	for i in needs.size():
		_icon(_stat(String(needs[i][0])), 10, 10 + i * 19, 16.0)
		_bar(32, 15 + i * 19, 70, float(needs[i][1]), 6.0)
	# the land's own bar, beside: drawn down at the cast, healing after
	_r(s.x - 110, 6, 104, 26, Color(Palette.PANEL, 0.9))
	_icon(_stat("realm"), s.x - 106, 10, 16.0)
	_bar(s.x - 84, 15, 70, 0.9 - 0.6 * sour, 6.0)


# 1.2 (dream_more_page): where to find out more: the moon over the hut (help dreams), the Almanac,
# Help, and a thumb held on a button until its card opens.
func _scene_more(s: Vector2) -> void:
	_r(0, 0, s.x, s.y, Palette.PANEL)
	var ph := fmod(_t, 8.0)
	var lit := int(_t / 2.0) % 3
	var w := (s.x - 40.0) / 3.0
	for i in 3:
		var x := 10.0 + i * (w + 10.0)
		var glow := (0.5 + 0.5 * sin(_t * 4.0)) if i == lit else 0.0
		_r(x - 2, 8, w + 4, 104, Color(Palette.HEARTH, 0.35 + 0.5 * glow) if i == lit else Palette.BORDER)
		_r(x, 10, w, 100, Color("1d2440") if i == 0 else Palette.PANEL_HI)
		match i:
			0:   # the moon over the hut: a dream after the night
				for k in 5:
					var tw := 0.5 + 0.5 * sin(_t * 2.0 + k * 1.3)
					_r(x + 8 + fmod(k * 37.0, w - 16.0), 16 + fmod(k * 23.0, 40.0), 2, 2, Color(1, 1, 0.85, tw))
				_c(x + w * 0.7, 32, 12, Color("f3ecc8"))
				_c(x + w * 0.7 + 5, 28, 10, Color("1d2440"))
				if defs != null and defs.has("structures", "hut"):
					_tex(TileArt.structure(defs.get_def("structures", "hut")), x + w * 0.5 - 16.0, 70, 1.0, false, Color(0.7, 0.72, 0.9))
			1:
				_icon(_stat("almanac"), x + w * 0.5 - 28.0, 32, 56.0)
			2:
				_icon(_stat("help"), x + w * 0.5 - 28.0, 32, 56.0)
	# a button, held: its card opens
	var bx := s.x * 0.18
	var by := s.y - 96.0
	var bw := s.x * 0.64
	var down := ph >= 1.0 and ph < 5.0
	_r(bx - 2, by - 2, bw + 4, 52, Palette.BUTTON_BORDER)
	_r(bx, by, bw, 48, Palette.BUTTON.darkened(0.15) if down else Palette.BUTTON)
	_icon(_stat("tool"), bx + 10, by + 10, 28.0)
	_r(bx + 48, by + 16, bw * 0.5, 5, INK)
	_r(bx + 48, by + 28, bw * 0.3, 4, Color(INK, 0.6))
	_r(bx + bw - 12, by, 12, 12, Palette.BUTTON_BORDER)   # the folded corner: there's more to read
	if down:
		var held := clampf((ph - 1.0) / 0.8, 0.0, 1.0)
		_r(bx, by + 44, bw * held, 4, Palette.PROGRESS)
	var thumb_y := by + 18.0 - (0.0 if down else 30.0 + 20.0 * clampf(absf(ph - 6.0), 0.0, 1.0) + 4.0 * sin(_t * 3.0))
	_c(bx + bw * 0.62, thumb_y + 30.0, 16.0, SKIN)
	_r(bx + bw * 0.62 - 16.0, thumb_y + 30.0, 32, 60, SKIN)
	# the card, risen over it
	var open := 0.0
	if ph >= 1.8 and ph < 6.2:
		open = _ease((ph - 1.8) / 0.4) * (1.0 - _ease((ph - 5.8) / 0.4))
	if open > 0.0:
		var ch := 92.0 * open
		var cy := by - 14.0 - ch
		_r(bx - 4, cy - 2, bw + 8, ch + 4, Palette.BUTTON_BORDER)
		_r(bx - 2, cy, bw + 4, ch, Palette.PANEL_HI)
		if open > 0.6:
			for k in 4:
				_r(bx + 10, cy + 12 + k * 18, (bw - 20) * (1.0 - 0.15 * (k % 3)), 4, Color(Palette.TEXT, 0.7))


# 1.2 (help_dreams): asleep under the moon, a dream of what was just met: its pictures float in the
# dream cloud over the sleeper.
func _scene_dream(s: Vector2) -> void:
	var gy := floorf(s.y * 0.7 / P) * P
	_sky(s, gy, [Color("101633"), Color("2a3466")])
	for k in 14:
		var tw := 0.4 + 0.6 * (0.5 + 0.5 * sin(_t * (1.0 + k * 0.17) + k))
		_r(fmod(k * 53.0 + 11.0, s.x), fmod(k * 31.0 + 7.0, gy - 10.0), 2, 2, Color(1, 1, 0.85, tw))
	_c(s.x - 52.0, 40.0, 18.0, Color("f3ecc8"))
	_c(s.x - 45.0, 34.0, 15.0, Color("1f2850"))
	_ground(s, gy)
	_r(0, gy, s.x, s.y - gy, Color(0.05, 0.07, 0.2, 0.6))
	if defs != null and defs.has("structures", "hut"):
		_tex(TileArt.structure(defs.get_def("structures", "hut")), 10.0, gy - 30.0, 2.0, false, Color(0.6, 0.62, 0.85))
	# the sleeper, and the z's rising off them
	var sx := s.x * 0.42
	_tex(_me_tex(), sx, gy - 16.0 * P + 18.0, P, false, Color(0.7, 0.72, 0.9))
	for k in 3:
		var p := fmod(_t * 0.4 + k / 3.0, 1.0)
		_r(sx + 40.0 + p * 18.0, gy - 40.0 - p * 50.0, 6, 2, Color(1, 1, 1, 0.8 * (1.0 - p)))
		_r(sx + 44.0 + p * 18.0, gy - 44.0 - p * 50.0, 2, 4, Color(1, 1, 1, 0.8 * (1.0 - p)))
		_r(sx + 40.0 + p * 18.0, gy - 46.0 - p * 50.0, 6, 2, Color(1, 1, 1, 0.8 * (1.0 - p)))
	# the dream cloud: what was met, floating
	var cx := s.x * 0.5
	var cy := gy * 0.48
	var breathe := 1.0 + 0.03 * sin(_t * 1.5)
	for b in [[-70, 0, 46], [-25, -18, 54], [30, -14, 52], [72, 4, 42], [0, 18, 50]]:
		_c(cx + float(b[0]) * breathe, cy + float(b[1]), float(b[2]) * breathe, Color(0.92, 0.92, 1.0, 0.16))
	_c(sx + 50.0, gy - 70.0, 6.0, Color(0.92, 0.92, 1.0, 0.2))
	_c(sx + 64.0, gy - 92.0, 9.0, Color(0.92, 0.92, 1.0, 0.2))
	var n := _pics.size()
	for i in n:
		var px := cx + (float(i) - (n - 1) / 2.0) * 70.0 - 24.0
		var py := cy - 24.0 + sin(_t * 1.4 + i * 2.1) * 8.0
		_icon(_pic(String(_pics[i])), px, py, 48.0, Color(1, 1, 1, 0.65 + 0.35 * sin(_t * 0.9 + i)))
