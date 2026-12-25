extends Node
## Music, ambience and sound effects (0.14; after 4hex's sound.gd). One instance lives under
## main.gd; everything else calls the static functions (`Sound.mood("day")`,
## `Sound.sfx("click")`), which do nothing when there's no instance (the headless checks).
##
## The music is paced the way RimWorld paces its own: play one whole track, then leave
## silence, then another; never looping, never filling every second. Calm moods wait
## 60-100 s between tracks, danger 15-25 s; a mood's first track comes a little after
## the mood does; the track just played is never the next one; when the mood changes
## under a track that doesn't suit it, the track fades over 3 s.
##
## Ambience is three loops whose levels the game sets every frame (`Sound.air(daylight,
## fire)`): birdsong by day, crickets by night, a fire's crackle beside a lit one. They
## sink while a track plays and swell in the gaps, so the dead air isn't silent.
##
## Music and ambience share the Music bus, effects the Effects bus; each can be turned
## off in the menu, and the choice is kept in user://settings.cfg.

const SETTINGS := "user://settings.cfg"
const MUSIC := "res://audio/music/%s.ogg"
const SFX := "res://audio/sfx/%s.ogg"
const AMBIENCE := "res://audio/ambience/%s.ogg"

## Tracks each mood draws on (game/audio/music, see CREDITS.md).
const POOLS := {
	"title": ["title_town_theme"],
	"day": ["day_peaceful_place", "day_lake_land", "day_woodland", "day_festival", "day_bards_tale",
		"day_old_tower_inn", "day_harvest_season", "day_exploration", "day_minstrel_dance"],
	"night": ["night_mystery_forest", "night_snowfall", "night_soliloquy", "night_rising_moon", "night_lament",
		"night_winged_forest", "night_field_of_dreams"],
	"danger": ["danger_dark_forest", "danger_forest_theme", "danger_medieval_battle"],
	"credits": ["night_soliloquy"],
}
const FIRST_TRACK := {}
## 0.98 (song_credit; the designer: "song title, artist, and licence shown top-left while a song
## plays"): each track's [title, artist, licence], from CREDITS.md. Every track in POOLS has one
## (tests/test_ui_story098.py holds it). The map shows it as a track starts (hud.gd `_song`).
const TRACKS := {
	"title_town_theme": ["Town Theme RPG", "cynicmusic", "CC0"],
	"day_peaceful_place": ["Peaceful Place", "Alexandr Zhelanov", "CC-BY 3.0"],
	"day_lake_land": ["Path to Lake Land", "Alexandr Zhelanov", "CC-BY 3.0"],
	"day_woodland": ["Woodland Fantasy", "Matthew Pablo", "CC-BY 3.0"],
	"day_festival": ["Enchanted Festival", "Matthew Pablo", "CC-BY 3.0"],
	"day_bards_tale": ["Medieval: The Bard's Tale", "RandomMind", "CC0"],
	"day_old_tower_inn": ["Medieval: The Old Tower Inn", "RandomMind", "CC0"],
	"day_harvest_season": ["Medieval: Harvest Season", "RandomMind", "CC0"],
	"day_exploration": ["Medieval: Exploration", "RandomMind", "CC0"],
	"day_minstrel_dance": ["Medieval: Minstrel Dance", "RandomMind", "CC0"],
	"night_mystery_forest": ["Mystery Forest", "Alexandr Zhelanov", "CC-BY 3.0"],
	"night_snowfall": ["Snowfall", "Kistol", "CC0"],
	"night_soliloquy": ["Soliloquy", "Matthew Pablo", "CC-BY 3.0"],
	"night_rising_moon": ["Fantasy: Rising Moon", "RandomMind", "CC0"],
	"night_lament": ["Fantasy: Lament for a Warrior's Soul", "RandomMind", "CC0"],
	"night_winged_forest": ["The Winged Forest", "Tsorthan Grove", "CC0"],
	"night_field_of_dreams": ["The Field Of Dreams", "pauliuw", "CC0"],
	"danger_dark_forest": ["Dark Forest", "Alexandr Zhelanov", "CC-BY 4.0"],
	"danger_forest_theme": ["Dark Forest Theme", "cynicmusic", "CC0"],
	"danger_medieval_battle": ["Medieval: Battle", "RandomMind", "CC0"],
}
const GAP := {"title": Vector2(20, 30), "day": Vector2(60, 100), "night": Vector2(70, 110), "danger": Vector2(15, 25), "credits": Vector2(10, 15)}
const FIRST_DELAY := {"title": 0.6, "day": 8.0, "night": 10.0, "danger": 1.0, "credits": 1.0}
const LOOPS := ["day", "night", "fire"]
const UNDER_MUSIC := 0.25   # how much of the ambience is left while a track plays
const AMBIENT_RATE := 0.25
const FADE := 3.0
const RECENT := 8
const VOICES := 8

static var _it = null  # the one Sound (1.0: made by the boot screen as the title shows, else by main.gd)

var music_on := true
var effects_on := true
var _music: AudioStreamPlayer
var _loops := {}   # name -> AudioStreamPlayer
var _want := {"day": 0.0, "night": 0.0, "fire": 0.0}
var _level := {"day": 0.0, "night": 0.0, "fire": 0.0}
var _voices: Array[AudioStreamPlayer] = []
var _mood := ""
var _track := ""  # what's playing (or fading), "" in the gaps
var _fading := 0.0  # seconds of fade left, 0 when not fading
var _next_at := INF  # when the next track starts, in _now's seconds
var _now := 0.0
var _recent: Array[String] = []
var _first := false  # the next track is this mood's first (FIRST_TRACK applies)
var _streams := {}
var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	_it = self
	process_mode = Node.PROCESS_MODE_ALWAYS
	_rng.randomize()
	for bus in ["Music", "Effects"]:
		if AudioServer.get_bus_index(bus) == -1:
			AudioServer.add_bus()
			AudioServer.set_bus_name(AudioServer.bus_count - 1, bus)
			AudioServer.set_bus_send(AudioServer.bus_count - 1, "Master")
	_music = AudioStreamPlayer.new()
	_music.bus = "Music"
	_music.finished.connect(_track_ended)
	add_child(_music)
	for name in LOOPS:
		var lp := AudioStreamPlayer.new()
		lp.bus = "Music"
		lp.volume_db = -80.0
		add_child(lp)
		_loops[name] = lp
	for i in VOICES:
		var p := AudioStreamPlayer.new()
		p.bus = "Effects"
		add_child(p)
		_voices.append(p)
	var cfg := ConfigFile.new()
	if cfg.load(SETTINGS) == OK:
		music_on = cfg.get_value("sound", "music", true)
		effects_on = cfg.get_value("sound", "effects", true)
	_apply()
	get_tree().node_added.connect(_on_node_added)


func _exit_tree() -> void:
	if _it == self:
		_it = null


# ---------------------------------------------------------------- the static calls

## Sets what the music is for: "title", "day", "night", "danger", "credits", or "quiet".
static func mood(m: String) -> void:
	if _it != null:
		_it._set_mood(m)


## Plays a sound effect from game/audio/sfx; `db` adjusts it, `vary` detunes it a
## little so a sound heard often doesn't repeat exactly.
static func sfx(name: String, db := 0.0, vary := 0.0) -> void:
	if _it != null:
		_it._play_sfx(name, db, vary)


## The air: how light it is (0..1) and whether a lit fire is close. Sets the ambience.
static func air(daylight: float, fire: bool) -> void:
	if _it != null:
		_it._want = {"day": daylight * 0.7, "night": (1.0 - daylight) * 0.6, "fire": 0.8 if fire else 0.0}


static func is_music_on() -> bool:
	return _it == null or _it.music_on


static func is_effects_on() -> bool:
	return _it == null or _it.effects_on


static func set_music(on: bool) -> void:
	if _it != null:
		_it.music_on = on
		_it._apply()
		_it._save()


static func set_effects(on: bool) -> void:
	if _it != null:
		_it.effects_on = on
		_it._apply()
		_it._save()


## 0.98: the track playing now ("" in a gap, while it fades out, or with the music off).
static func now_playing() -> String:
	if _it == null or not _it.music_on or _it._fading > 0.0:
		return ""
	return _it._track


## 0.98: "“Peaceful Place”" over "Alexandr Zhelanov · CC-BY 3.0" ("" for an unknown track).
static func credit_words(track: String) -> String:
	var c: Array = TRACKS.get(track, [])
	if c.size() < 3:
		return ""
	return "“%s”\n%s · %s" % [c[0], c[1], c[2]]


## The current mood and track, for the checks.
static func state() -> Dictionary:
	if _it == null:
		return {}
	return {"mood": _it._mood, "track": _it._track, "next_in": _it._next_at - _it._now, "fading": _it._fading > 0.0}


# ---------------------------------------------------------------- the workings

func _set_mood(m: String) -> void:
	if m == _mood:
		return
	var was := _mood
	_mood = m
	_first = true
	var pool: Array = POOLS.get(m, [])
	if _track != "" and pool.has(_track) and _fading == 0.0:
		return  # the track playing suits this mood too: it carries on
	# 1.0 (title_music; the designer: "continue the title music when the main map loads"): the
	# title's song plays on into the map unbroken; the day's or night's music follows it after a gap
	if _track != "" and _fading == 0.0 and was == "title" and m in ["day", "night"] and _music.playing:
		return
	if _track != "" and _fading == 0.0:
		if _music.playing:
			_fading = FADE
		else:
			_track = ""
	_next_at = INF if pool.is_empty() else _now + _fading + FIRST_DELAY.get(m, 0.0)


func _process(delta: float) -> void:
	_now += delta
	if _fading > 0.0:
		_fading -= delta
		_music.volume_db = linear_to_db(maxf(0.001, _fading / FADE))
		if _fading <= 0.0:
			_fading = 0.0
			_music.stop()
			_track = ""
	if _track == "" and _now >= _next_at:
		_start_track()
	var duck: float = UNDER_MUSIC if _track != "" and _fading == 0.0 else 1.0
	for name in LOOPS:
		var lp: AudioStreamPlayer = _loops[name]
		var target: float = float(_want[name]) * (duck if name != "fire" else 1.0)
		if _mood in ["title", "credits", ""]:
			target = 0.5 if name == "day" and _mood == "title" else 0.0
		_level[name] = move_toward(float(_level[name]), target, delta * AMBIENT_RATE)
		if float(_level[name]) > 0.001:
			if not lp.playing:
				var s: AudioStream = _load(AMBIENCE % name)
				if s != null:
					if "loop" in s:
						s.loop = true
					lp.stream = s
					lp.play(_rng.randf_range(0.0, 8.0))
			lp.volume_db = linear_to_db(float(_level[name]))
		elif lp.playing:
			lp.stop()


func _start_track() -> void:
	var pool: Array = POOLS.get(_mood, [])
	if pool.is_empty():
		_next_at = INF
		return
	var name: String = FIRST_TRACK.get(_mood, "") if _first else ""
	_first = false
	if name == "":
		var fresh := pool.filter(func(t): return not t in _recent)
		if fresh.is_empty():  # all heard lately: forget them, but not the one just played
			var last: String = _recent.back() if not _recent.is_empty() else ""
			_recent.assign(_recent.filter(func(t): return not t in pool or t == last))
			fresh = pool.filter(func(t): return not t in _recent)
			if fresh.is_empty():
				fresh = pool.duplicate()
		name = fresh[_rng.randi() % fresh.size()]
	var s: AudioStream = _load(MUSIC % name)
	_next_at = INF
	if s == null:
		return
	if "loop" in s:
		s.loop = false
	_track = name
	_recent.append(name)
	while _recent.size() > RECENT:
		_recent.pop_front()
	_music.stream = s
	_music.volume_db = 0.0
	_music.play()


func _track_ended() -> void:
	if _fading > 0.0:
		return
	_track = ""
	var gap: Vector2 = GAP.get(_mood, Vector2(INF, INF))
	_next_at = _now + _rng.randf_range(gap.x, gap.y) if gap.x < INF else INF


func _play_sfx(name: String, db: float, vary: float) -> void:
	if not effects_on:
		return
	var s: AudioStream = _load(SFX % name)
	if s == null:
		return
	var p: AudioStreamPlayer = null
	for v in _voices:
		if not v.playing:
			p = v
			break
	if p == null:  # all busy: the oldest-started voice gives way
		p = _voices.pop_front()
		_voices.append(p)
	p.stream = s
	p.volume_db = db
	p.pitch_scale = 1.0 + _rng.randf_range(-vary, vary)
	p.play()


func _load(path: String) -> AudioStream:
	if not _streams.has(path):
		_streams[path] = load(path) if ResourceLoader.exists(path) else null
	return _streams[path]


func _apply() -> void:
	AudioServer.set_bus_mute(AudioServer.get_bus_index("Music"), not music_on)
	AudioServer.set_bus_mute(AudioServer.get_bus_index("Effects"), not effects_on)


func _save() -> void:
	var cfg := ConfigFile.new()
	cfg.load(SETTINGS)
	cfg.set_value("sound", "music", music_on)
	cfg.set_value("sound", "effects", effects_on)
	cfg.save(SETTINGS)


## Every button clicks when pressed, unless it carries the "quiet" meta (one with its
## own sound).
func _on_node_added(n: Node) -> void:
	if n is BaseButton and not n.has_meta("quiet") and not n.has_meta("clicks"):
		n.set_meta("clicks", true)  # a button re-entering the tree keeps its one connection
		n.pressed.connect(_click.bind(n))


func _click(b: BaseButton) -> void:
	if not b.has_meta("quiet"):
		_play_sfx("click", 0.0, 0.03)
