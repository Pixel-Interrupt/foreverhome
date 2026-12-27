extends Node
const Words := preload("res://sim/core/words.gd")   # 0.93: lists take the serial comma
## The game's controller: starts up (data -> world), runs time while the hold button is
## down, saves, and connects the map, HUD and menu to the simulation through Commands.
##
## Time (design 4.1): the world moves only while the player holds the button, at
## game_minutes_per_real_second, in whole ticks (Sim.TICK). Sleep is the one jump.
## Saving: in the background every couple of seconds while time runs, when the button is
## let go, after each command, and in the foreground when Android pauses or closes the app.
##
## `-- --self-check` loads the data from an exported pack and quits (tests/test_pack.py);
## `-- --world-dir DIR` keeps the world somewhere other than user://world (tests).

const Defs := preload("res://sim/defs/defs.gd")
const Prof := preload("res://sim/core/prof.gd")
const Lazy := preload("res://sim/core/lazy.gd")
const World := preload("res://sim/state/world.gd")
const Store := preload("res://sim/save/store.gd")
const PlainNotes := preload("res://view/plain_notes.gd")   # the data's notes as the player reads them
const TileArt := preload("res://view/tile_art.gd")   # 0.55: the terrain plan, on the loading thread
const Export := preload("res://sim/save/export.gd")
const Commands := preload("res://sim/core/commands.gd")
const Clock := preload("res://sim/core/clock.gd")
const Sim := preload("res://sim/sim.gd")
const Movement := preload("res://sim/systems/movement.gd")
const Palette := preload("res://view/palette.gd")
const UI := preload("res://view/ui_theme.gd")
const FamilyTree := preload("res://view/family_tree.gd")   # 1.1: the family sheet as a tree
const EventText := preload("res://view/event_text.gd")
const Places := preload("res://sim/systems/places.gd")
const Newcomer := preload("res://sim/systems/newcomer.gd")   # 0.38 playtest: settling an empty village
const MapView := preload("res://view/map_view.gd")
const Hud := preload("res://view/hud.gd")
const MenuPanel := preload("res://view/menu_panel.gd")
const Pathing := preload("res://sim/systems/pathing.gd")
const Needs := preload("res://sim/systems/needs.gd")
## 1.0 (belonging_lonely): the Belonging sheet's words for what everyday life gives (Needs.together_parts).
const TOGETHER_WORDS := {"home": "You live with others.", "work": "You pull your weight at home.", "talk": "You've talked with people lately.", "feast": "You sat down to a feast lately."}
const Weather := preload("res://sim/systems/weather.gd")
const Work := preload("res://sim/systems/work.gd")
const Tools := preload("res://sim/systems/tools.gd")   # 0.54.2: tools in tiers, the tool slot
const GearWords := preload("res://view/gear_words.gd")   # 0.61: a craft's gear at a glance, against what's worn
const Dress := preload("res://view/dress.gd")   # 0.96: the character sheet's picture, in what you have on
const ToolWords := preload("res://view/tool_words.gd")   # 0.43: what the axe and the knife are for, on the Do rows
const SlotArt := preload("res://view/slot_art.gd")   # 0.68: every slot, an empty one's outline and card
const Pouch := preload("res://sim/systems/pouch.gd")   # 0.68: coin pouches
const Belt := preload("res://sim/systems/belt.gd")   # 0.92: the potion belt
const TripKit := preload("res://sim/systems/trip_kit.gd")   # 0.92: kit drawn for a trip
const Building := preload("res://sim/systems/building.gd")
const Fire := preload("res://sim/systems/fire.gd")
const Inventory := preload("res://sim/systems/inventory.gd")
const Spoilage := preload("res://sim/systems/spoilage.gd")
const Sheet := preload("res://view/sheet.gd")
const Rows := preload("res://view/rows.gd")   # 0.65: compact rows, times
const ItemChips := preload("res://view/item_chips.gd")   # 0.65: a thing's stats as chips
const Social := preload("res://sim/systems/social.gd")
const Requests := preload("res://sim/systems/requests.gd")
const ChoreList := preload("res://sim/systems/chore_list.gd")   # 0.43: the chore board's lists, and asking from it
const Priorities := preload("res://sim/systems/priorities.gd")
const AwaySummary := preload("res://view/away_summary.gd")
const Villages := preload("res://sim/systems/villages.gd")   # 0.51: every place a village with a name
const Projects := preload("res://sim/systems/projects.gd")   # 1.0: a village's project
const StartCards := preload("res://sim/systems/start_cards.gd")   # 0.70: the villages a new character may start in
const Bent := preload("res://sim/systems/bent.gd")   # 0.54: themed villages (the chore board, the Talk sheet)
const Covenant := preload("res://sim/systems/covenant.gd")   # 0.84: a village's covenant, leaving it, challenging its head
const Expel := preload("res://sim/systems/expel.gd")   # 0.96: a head telling someone to leave, and the head's card about a breaker
const Gods := preload("res://sim/systems/gods.gd")   # 0.81: the six gods (the Character sheet, Do, the chore board, Talk)
const Worship := preload("res://sim/systems/worship.gd")   # 0.60: the day of prayer (the chore board, Do, the Belonging sheet)
const Succession := preload("res://sim/systems/succession.gd")
const HelpScreen := preload("res://view/help_screen.gd")
const YearCard := preload("res://view/year_card.gd")   # 0.28
const Climate := preload("res://sim/systems/climate.gd")   # 1.0 (climate_rows): the live land's band of the world
const AlmanacScreen := preload("res://view/almanac_screen.gd")   # 0.28
const SeasonCard := preload("res://view/season_card.gd")         # 0.29
const SeasonFrame := preload("res://view/season_frame.gd")
const Almanac := preload("res://sim/systems/almanac.gd")
const Minigames := preload("res://view/minigames.gd")   # 0.25: practice under a teacher, played
const Minimap := preload("res://view/minimap.gd")
const Atlas := preload("res://sim/systems/atlas.gd")   # 0.79 Here Be Dragons: the world of maps
const LandsDigest := preload("res://view/lands_digest.gd")   # 0.84: what the reading screens keep of the lands left
const CrossingScreen := preload("res://view/crossing_screen.gd")   # 0.79: between maps
const TitleScreen := preload("res://view/title_screen.gd")
const Sound := preload("res://view/sound.gd")
const PerfLog := preload("res://view/perf_log.gd")
const Features := preload("res://sim/core/features.gd")   # 0.79.2: the speed tests switch the view's own parts
const CreditsScreen := preload("res://view/credits_screen.gd")
const ChangesScreen := preload("res://view/changes_screen.gd")   # 0.61: Menu → Changes
const NewWorldScreen := preload("res://view/new_world_screen.gd")   # 0.51: world setup and the character, before a world is founded

const HistoryScreens := preload("res://view/history_screens.gd")
const LifePages := preload("res://view/life_pages.gd")   # 0.94: a life, looked back on, at its end
const Trial := preload("res://sim/save/trial.gd")   # 0.98 (npe_switch): "Try as a new player", the real world kept aside
const NewLand := preload("res://sim/systems/new_land.gd")   # 0.94: a new character on a land the line never lived on
const Graves := preload("res://sim/systems/graves.gd")   # 0.45: headstones, burial grounds, carrying a grave
const Kin := preload("res://sim/systems/kin.gd")         # 0.45: the family tree
const Settling := preload("res://sim/systems/settling.gd")   # 0.56: partners from far away, and apart
const LifeStory := preload("res://view/life_story.gd")   # 0.45: a grave says where they lie
const Sally := preload("res://sim/systems/sally.gd")   # 0.66: lead them out
const Trip := preload("res://sim/systems/trip.gd")   # 0.67: bands for your own endeavours
const Parties := preload("res://sim/systems/parties.gd")   # 1.2: work parties (join one)
const Orders := preload("res://sim/systems/orders.gd")   # 0.79: band orders
const Pacts := preload("res://sim/systems/pacts.gd")   # 0.69: pacts between villages, tithes, the Realm
const Known := preload("res://sim/systems/known.gd")   # 0.72: what the household has heard of the other villages
const Defend := preload("res://sim/systems/defend.gd")   # 0.69: a call to arms from a pact partner
const Threat := preload("res://sim/systems/threat.gd")   # 0.67: a band member's worth in a fight
const Trouble := preload("res://sim/systems/trouble.gd")   # 0.67: what a raid goes against
const Formations := preload("res://sim/systems/formations.gd")   # 0.67: formations
const FormationPic := preload("res://view/formation_pic.gd")   # 0.67: a formation's picture, and the six to choose from
const Combat := preload("res://sim/systems/combat.gd")   # slice 3: the combat screen calls only docs/COMBAT_PLAN.md's API
const Rouse := preload("res://sim/systems/rouse.gd")   # 0.45: waking sleepers, rousing the house
const NightTent := preload("res://view/night_tent.gd")   # 0.46: the picture while the night passes
const Magic := preload("res://sim/systems/magic.gd")     # slice 4: the Cast list, spell lessons, what a glow is doing
const Tutor := preload("res://sim/systems/tutor.gd")     # 0.82: offering to teach
const Dark := preload("res://sim/systems/dark.gd")       # slice 6: the Cast list's "(from <name>)" lines, the symptoms, the witnesses
const Injuries := preload("res://sim/systems/injuries.gd")   # 0.40: treating others
const Unmake := preload("res://sim/systems/unmake.gd")   # 0.46: taking things apart
const Knowledge := preload("res://sim/systems/knowledge.gd")   # 0.68: what you know how to make and build
const Tents := preload("res://sim/systems/tents.gd")   # 0.62: a tent carried and pitched
const Calligraphy := preload("res://sim/systems/calligraphy.gd")   # 0.68: written plans
const Hemp := preload("res://sim/systems/hemp.gd")   # 0.68: hemp retted in water
const Piles := preload("res://sim/systems/piles.gd")   # 0.72: piles left lying, tidied into a place's stores
const Rafts := preload("res://sim/systems/rafts.gd")   # 0.62: rafts on the water
const DoingWords := preload("res://view/doing_words.gd")   # 0.96: the hold button's doing word
const Paths := preload("res://sim/systems/paths.gd")   # 0.53: paths laid and worn
const Saplings := preload("res://sim/systems/saplings.gd")   # 0.54: young trees and berry bushes
const Snares := preload("res://sim/systems/snares.gd")   # 0.96: snares set on the map
const Tracks := preload("res://sim/systems/tracks.gd")   # 1.1: tracks read on the ground
const Oaksong := preload("res://sim/systems/oaksong.gd")   # 0.95: Oaksinging (the Cast tab's songs)
const Sward := preload("res://sim/systems/sward.gd")   # 0.68: fescue sown in pens
const Remedies := preload("res://sim/systems/remedies.gd")   # 0.46: remedies
const Poison := preload("res://sim/systems/poison.gd")   # 0.46: the poisoner's craft
const Disease := preload("res://sim/systems/disease.gd")  # slice 5: the health sheet and chip
const Contagion := preload("res://sim/systems/contagion.gd")  # 0.50: keeping apart, keeping away
const Vermin := preload("res://sim/systems/vermin.gd")  # 0.50: mice in the stores
const Hardening := preload("res://sim/systems/hardening.gd")  # slice 6: the need sheet says when a body has got used to a want
const Offers := preload("res://sim/systems/offers.gd")  # 0.12: offers from the people around you
const Parity := preload("res://sim/systems/parity.gd")  # 0.94: a poisoning you saw
const Pets := preload("res://sim/systems/pets.gd")  # 0.72: a hungry pet comes to you; a starving one calls on you
const Petitions := preload("res://sim/systems/petitions.gd")  # 0.39: the storyteller's petitions
const Light := preload("res://sim/systems/light.gd")  # 0.12: torches, lanterns, a light spell
const Farming := preload("res://sim/systems/farming.gd")  # slice 4: the Do sheet's crop work and the fields' toasts
const Soil := preload("res://sim/systems/soil.gd")  # 0.70: a field's heart (the Do rows' chips)
const Trade := preload("res://sim/systems/trade.gd")
const Pricing := preload("res://sim/systems/pricing.gd")   # 0.71: a lot priced unit by unit, and why
const Kindness := preload("res://sim/systems/kindness.gd")   # 0.16: favours and gifts in the talk sheet
const News := preload("res://sim/systems/news.gd")   # 0.38: word gets around
const NewsText := preload("res://view/news_text.gd")
const NewsFind := preload("res://sim/systems/news_find.gd")   # 0.96: the News sheet's filters
const EffectWords := preload("res://view/effect_words.gd")   # 1.2: the Health sheet's "On you now"
const HelpDreams := preload("res://sim/systems/help_dreams.gd")   # 1.2: a page after a night now and then
const ScreenSettings := preload("res://view/screen_settings.gd")   # 1.2: the help dreams setting
const Chores := preload("res://view/chores.gd")
const Tongues := preload("res://sim/systems/tongues.gd")   # 0.94: naming cultures on the sheets
const FeedWords := preload("res://view/feed_words.gd")   # 0.54.2: the herd's feed in words
const Cards := preload("res://sim/systems/cards.gd")   # 0.80: the fight's warning about casting (Cards.cast_warning)
const FightLog := preload("res://view/fight_log.gd")   # 0.80: the four kinds of line the fight log says
const StanceCards := preload("res://view/stance_cards.gd")   # 0.75: the player's stance cards on the screen
const FoundCard := preload("res://view/found_card.gd")   # 0.83: striking out, a village of your own (sim/systems/strikeout.gd)
const CampRows := preload("res://view/camp_rows.gd")   # 0.92: the permanent band's rows (sim/systems/camp_band.gd)
const CampBand := preload("res://sim/systems/camp_band.gd")   # 0.92
const BirthCard := preload("res://view/birth_card.gd")   # 0.84: a child of yours is born: name them
const DreamView := preload("res://view/dream_view.gd")   # 0.84 (dream): the tutorial dream for a new character
const ApprenticeCard := preload("res://view/apprentice_card.gd")   # 0.99: the apprenticeship a new character served
const BetweenScreens := preload("res://view/between_screens.gd")   # 1.0 (inbetween_screens): the five points before the dream
const Apprentice := preload("res://sim/systems/apprentice.gd")
const Dreaming := preload("res://sim/systems/dreaming.gd")   # 0.99: the dream's steps the screen marks (a need opened)
const Children := preload("res://sim/systems/children.gd")   # 0.84: children at home
const Stances := preload("res://sim/systems/stances.gd")   # 0.41: villagers' stances   # 0.38 playtest: the chore board on a hut
const Arms := preload("res://sim/systems/arms.gd")   # 0.42 (piece A): the hand, a shield's block, armour by slot, a weapon's badge
const Casting := preload("res://sim/systems/casting.gd")   # 0.58: staves and idols: what is held, imbuing
const Enchant := preload("res://sim/systems/enchant.gd")   # 0.64: enchantments: the Magic tab's Enchant rows, the cards and marks
const Hospitality := preload("res://sim/systems/hospitality.gd")   # 0.45: open doors to travellers
const Doors := preload("res://sim/systems/doors.gd")   # 0.49: doors shut to strangers
const Buildings := preload("res://sim/systems/buildings.gd")   # 0.40: what each building is for, and its state
const Bridges := preload("res://sim/systems/bridges.gd")   # 0.44: spans over water
const Theft := preload("res://sim/systems/theft.gd")   # 0.22: whose store it is, and who is watching
const Chest := preload("res://sim/systems/chest.gd")   # 0.99: personal chests
const AI := preload("res://sim/systems/ai.gd")
const Raids := preload("res://sim/systems/raids.gd")
const Dismantle := preload("res://sim/systems/dismantle.gd")   # 0.23: taking built things down
const Upgrades := preload("res://sim/systems/upgrades.gd")   # 0.46: a hut raised to a stone house where it stands
const Wear := preload("res://sim/systems/wear.gd")   # 0.47: wear, mending, ruin and clearing
const Burning := preload("res://sim/systems/burning.gd")   # 0.77: setting alight, fighting fires, razing
const Salt := preload("res://sim/systems/salt.gd")   # 0.77: salted ground
const Quality := preload("res://sim/systems/quality.gd")   # 0.30: grades on made gear, materials saved
const Livestock := preload("res://sim/systems/livestock.gd")
const Pens := preload("res://sim/systems/pens.gd")   # 0.57: room in a pen
const Wildlife := preload("res://sim/systems/wildlife.gd")   # 0.57: rabbits and deer on the land  # slice 5: the kept animals' sheet, the Do sheet's animal work, the herd's toasts
const Feral := preload("res://sim/systems/feral.gd")  # 0.48: goats and hens gone wild, out on the land
const Strain := preload("res://sim/systems/strain.gd")  # 0.50: magic's price on the land (the Magic tab, the inspector, the chore board)
const Bands := preload("res://sim/systems/bands.gd")      # 0.77: the bands on the map (Realm's rows, a band's sheet)
const Culture := preload("res://sim/systems/culture.gd")   # 0.78: draw and borders (Realm's rows, the map's lines)
const Prosperity := preload("res://sim/systems/prosperity.gd")   # 0.82: how well off, as a chip on Realm's villages
const Groups := preload("res://sim/systems/groups.gd")      # slice 6: the Lead sheet (members, leave), a group's toasts
const Peoples := preload("res://sim/systems/peoples.gd")    # the peoples (format 14): who someone is, on the talk, inspect and Character sheets
const Sight := preload("res://sim/systems/sight.gd")        # 0.50: who could use a hand
const Asks := preload("res://sim/systems/asks.gd")          # 0.50: people asking for help
const Services := preload("res://sim/systems/services.gd")  # 0.59: services offered to a village
const SightText := preload("res://view/sight_text.gd")
const FaithLog := preload("res://view/faith_log.gd")   # 0.97: every change to the player's favour (Menu → Faith, the waking line)
const AimText := preload("res://view/aim_text.gd")   # 0.76: a life's path, omens, dreams, caches, maps
const Aims := preload("res://sim/systems/aims.gd")
const Maps := preload("res://sim/systems/maps.gd")
const Explore := preload("res://sim/systems/explore.gd")   # 0.76: how much of the land is seen (the Do sheet's maps)
const Lands := preload("res://sim/systems/lands.gd")   # 0.92.1: the lands' thumbs of real ground (backfilled once at start-up)
const Couples := preload("res://sim/systems/couples.gd")   # 0.92.1: close kin (a stranger's god)
const ReputeText := preload("res://view/repute_text.gd")   # 0.59: reputation in words
const Share := preload("res://sim/systems/share.gd")        # 0.50: pulling your weight (Mood, Character, the chore board)
const Nature := preload("res://sim/systems/nature.gd")      # 0.54.2: the player's nature, earned (the Character sheet)
const Land := preload("res://sim/systems/land.gd")          # 0.50: the land feels its numbers (the inspector, Do)
const ArenaView := preload("res://view/arena_view.gd")   # 0.66: practice fights on a world of their own (never saved)
const Years := preload("res://sim/systems/years.gd")        # 0.50: lean and good years (the season card)

## Events the combat screen turns into toasts (and a flash of the sprite that was hit).
const COMBAT_EVENTS := ["attacked", "killed", "injured", "morale_broke", "fled", "fight_over", "got_away", "ally_joined", "treated", "injury_healed", "hunted", "took_up", "gave_ground", "covered", "held_back", "rallied", "roused", "charged"]   # 0.50.3: a hurt boar charging   # 0.45: a panic steadied, the house roused   # 0.43: a change of weapon, giving ground; 0.44: fighting together
const STR_MAX := 10   # Strength when the data gives none (0.95: Strength lost in a fight is `wounds`; a character made with Strength 9 isn't hurt)

## 0.28: every 2 s cost a 120 to 145 ms freeze on the phone each time, while walking (playtest:
## "the game snaps/rubber bands on regular intervals"). 0.79, the save policy (designer,
## 2026-12-06): never while time runs or the pad is held (the 30 s autosave and the save on a
## pad's lift are gone: each was a 38-66 ms frame on the phone). A save is asked for when the game
## pauses itself (a card or a sheet opens, `_stop_time`: sleep, a death, a menu...; the night ends;
## Wait/Work goes off, by the player or as a job ends) and is made at once if time stands still,
## else at the next moment it does (`_save_wanted`); and when the app is paused, loses focus or
## closes (`_save_now`). The safety net: SAFETY_NET_MSEC since the last save, the next still moment.
## A command given while time stands still leaves the world `dirty`, saved by the next of those.
const SAFETY_NET_MSEC := 300000
const ROUTE_BY_TAP := false     # tap the map to plan a route (off: the d-pad walks)
const MAX_TICKS_PER_FRAME := 120   # after a stalled frame, catch up at most 10 game minutes

var version: String = ProjectSettings.get_setting("application/config/version")
var defs: Defs
var store: Store
var world: World
var dirty := false
var holding := false
var _pad_dir := Vector2i.ZERO   # the d-pad's direction while it's held (ZERO: held in the dead zone)
var _pad_held := false
var _tap_waiting := false        # 0.62.1: the pad pressed while a step was landing: its own step not yet begun
var _tap_owed := Vector2i.ZERO   # 0.62.1: lifted before then: the step to take when the one under way lands
var frame_ms := [0.0, 0.0, 0.0, 0.0, 0.0]   # 0.47: the last frame's ms: [all of _process, sim, map, hud, save] (benchmarks read it)
var _finishing_step := false    # the thumb lifted mid-step: the step completes rather than snapping back

var map_view: MapView
var hud: Hud
var menu: MenuPanel
var _fade: ColorRect
var _sleeping := false
var _spotted_shown := -1   # 0.94: the poisoning seen (its time) whose card has been shown
var _pet_call_shown := ""   # 0.72: the pet's call (its animal and time) whose sheet has been shown: each once
## 0.46 (playtest: "twelve seconds on the phone of just a black screen... a tent under the stars
## placeholder animation"): the night runs a slice a frame (Commands.rest_some) under a tent
## under the stars (view/night_tent.gd) whose sky follows the night. {cmd, kind, limit, since,
## hours, begun, done, t, p, ...}; {} when no night is under way.
var _night := {}
var _night_pic: NightPicture
## 0.46: time the screen runs on a slice a frame (a practice round's half hour): {end, then}
## (`then` is called once it is there); {} when none. Nothing else moves the clock meanwhile.
var _busy := {}
const NIGHT_SLICE_USEC := 12000   # the simulation's share of a frame while the night runs
## 0.57 (perf057; playtest: "a full night of rest takes a good 10-12 seconds of animation"): under
## the night's picture (the map hidden, nothing else drawn) the sleep takes up to 28 ms a frame,
## the sky at ~30 frames a second, not 12 ms at 60: fewer frames for the same steps, each paying
## its drawing and its wait for the screen's refresh. The steps and the world are the same.
const SLEEP_SLICE_USEC := 28000
const NIGHT_DAWN_SECONDS := 0.6   # the sky pales to dawn once the night is done
const NIGHT_FADE_IN := 0.35
const NIGHT_FADE_OUT := 0.6

class NightPicture extends Control:
	var t := 0.0
	var p := 0.0
	var drawn := 0   # times drawn (tools)
	var scene := {}   # 0.63: where and when the night is spent (main._night_scene)
	func _draw() -> void:
		drawn += 1
		NightTent.draw(self, size, t, p, NightTent.CELL, scene)
var _acc := 0.0                 # game seconds owed but not yet a whole tick
var _since_save := 0.0          # (kept for the Arena's list of the screen's memory; unused since 0.79)
var _save_wanted := false       # 0.79: a save asked for, made at the next moment time stands still
var _saved_msec := 0            # 0.79: when the last save was begun (the safety net)
var _pending_import: World
var _pending_import_file := ""
var _seen_events := 0           # events already turned into messages on screen
const NAME_EVENTS := ["named_animal", "tamed_animal", "bought_animal"]   # 0.64: events after which an animal is called something new
var _purged_seen := 0           # world.events_purged as of the last look (the log is pruned: the cursor follows)
var sheet: Sheet
var crossing_screen: CrossingScreen   # 0.79
var _cross := {}                      # 0.79: a crossing under way: {dir, task, from}
var _cross_said := ["freeze", 0, 1]   # ...the worker's last word (stage, done, total), under _cross_lock
var _cross_result := {}
var _cross_lock := Mutex.new()
var _pending_import_maps := {}        # 0.79: an import's other maps
var help_screen: HelpScreen
var almanac: AlmanacScreen
var minigames: Minigames
var minimap: Minimap
var credits_screen: CreditsScreen
var changes_screen: ChangesScreen
var _last_step_pos = null    # the tile the last footstep sounded on
var title: TitleScreen       # over everything at start: tap anywhere to continue (0.13)
var _placing := ""              # a structure being placed: a map tap shows it there, a second on it plans it
var _place_at := Vector2i(-1, -1)
var _moving_ground := ""        # 0.96: the place whose burial ground is being moved: a tap shows it there, a second moves it
var cards_ui: StanceCards       # 0.75: the stance cards' sheets (made on first use)
var found_ui: FoundCard         # 0.83: the card asking to found a village where you sleep (made on first use)
var camp_ui: CampRows           # 0.92: the permanent band's rows (made on first use)
var birth_ui: BirthCard         # 0.84: the card for a child of yours born (made on first use)
var dream_ui: DreamView         # 0.84 (dream): the tutorial dream: its offer, banner and waking (made on first use)
var appr_ui: ApprenticeCard     # 0.99: the apprenticeship card (made on first use)
var between_ui: BetweenScreens  # 1.0 (inbetween_screens): the screens before the dream (made on first use)
var _appr_due_check := false    # 0.99: a world loaded with the apprenticeship still to choose: asked once the title has gone
var arena: ArenaView            # 0.66: the Arena (view/arena_view.gd): while it is open, `world` is the bout's, never saved
var _trade := {}                # the Trade sheet's table: {of, give: {item: qty}, take: {item: qty}} (slice 5)


func _ready() -> void:
	if "--self-check" in OS.get_cmdline_user_args():
		_self_check()
		return
	_from_boot = boot != null   # 0.98: a switch starts the game again the way it was started
	if "--perf-view" in OS.get_cmdline_user_args():
		PerfLog.on = true   # (the tools' way to it, without the menu)
	set_perf_log(PerfLog.is_on())
	apply_speed_tests()   # 0.79.2
	get_tree().auto_accept_quit = false  # save first, then quit: see _notification
	if boot != null:
		# 0.40: started by the loading screen (view/boot.gd): the data and the world load on a
		# worker thread (nothing in sim/ touches the scene tree), then the screen is built a
		# few steps a frame (_boot_tick), so the hearth keeps smoking the whole time.
		_booting = true
		_boot_ms = Time.get_ticks_msec()
		_boot_task = WorkerThreadPool.add_task(_load_world, false, "load the world")
		return
	if not _load_world():
		_show_fatal(String(_fatal[0]), String(_fatal[1]))
		return
	var t2 := Time.get_ticks_msec()
	_build()
	print("startup: data + world %d ms, routes %d ms, screen %d ms" % [_load_ms[0], _load_ms[1], Time.get_ticks_msec() - t2])


## 0.40: the start-up's loading half, safe on a worker thread (no nodes): the data, the
## world (founded if there is none), the route grid and the households' priorities. False
## with `_fatal` = [heading, detail] when the world can't be opened.
var boot = null              # the loading screen, when the game was started by it (view/boot.gd sets this)
var early = null             # 1.0 (startup_8s): the data and the world, loaded by view/early_load.gd while these scripts compiled (boot sets it)
var _booting := false        # loading or building behind the loading screen: no play yet
var _boot_task := -1
var _boot_ms := 0
var _boot_steps: Array = []
var _boot_total := 0         # 1.1 (startup_bar): how many building steps there were (boot_progress)
var _fatal := []
var _load_ms := [0, 0]       # data + world, routes (ms)
var _step_ms := PackedStringArray()   # each building step's time, for the log
var _ui: CanvasLayer
var _insets := Vector2.ZERO
const BOOT_FRAME_MS := 30    # building steps run back to back until a frame has spent this long

func _load_world() -> bool:
	var t0 := Time.get_ticks_msec()
	# 1.0 (startup_8s): the loading screen may have loaded the data and the world already, while
	# these scripts compiled (view/early_load.gd); then only what follows the loading is done here.
	var e = early
	early = null
	var r: Dictionary
	if e != null and e.done:
		if not e.data_fatal.is_empty():
			_fatal = e.data_fatal
			return false
		defs = e.defs
		if e.recovered != "":
			print("TRIAL: %s" % e.recovered)
		store = e.store
		trial = e.trial
		r = e.result
		_terrain_plan = e.terrain_plan
	else:
		e = null
		defs = Defs.new()
		if not defs.load_dir("res://data"):
			_fatal = ["The game's data has problems", "\n".join(defs.errors)]
			return false
		# 0.98 (npe_switch): a switch to or from a trial the app was killed in the middle of, finished
		# (sim/save/trial.gd) before the world folder is opened
		var wdir := ProjectSettings.globalize_path(_arg("--world-dir", "user://world"))
		var fixed := Trial.recover(wdir)
		if fixed != "":
			print("TRIAL: %s" % fixed)
		store = Store.new(_arg("--world-dir", "user://world"))
		trial = Trial.active(store.dir)
		r = store.load_world(defs)
	if trial:
		print("TRIAL: a trial start; the real world is kept aside in %s" % Trial.base_of(store.dir).path_join(Trial.KEPT))
	if r.fatal != "":
		_fatal = ["The world can't be opened", r.fatal]
		return false
	world = r.world
	if world == null and _new_world_wanted():
		# 0.51: no world saved (a first install): the screen is built for a world as it comes,
		# held unsaved, and once the title has gone the new-world flow chooses the real one.
		_found_world(false)
		_new_world_due = true
	elif world == null:
		_found_world()
	elif not r.problems.is_empty():
		world.record("data_changed", [], {"problems": r.problems})
		_save_now()
	if world != null and Apprentice.due(world.pc_entity()):
		_appr_due_check = true   # 0.99: the app was closed before the apprenticeship was chosen
	if world != null:
		# 0.84 (lands): a world from before the player's line, once: the other lands' books, explored
		# maps and the reading screens' words brought onto it (reads each other land's file once)
		var lt := Time.get_ticks_msec()
		var read := LandsDigest.migrate(world, defs, store)
		if read > 0:
			print("lands: %d other lands brought onto the line in %d ms" % [read, Time.get_ticks_msec() - lt])
		var mine := LandsDigest.migrate_mine(world, defs, store)   # 0.91: the player's story in the lands left before it
		if mine > 0:
			print("lands: the player's story read from %d other lands" % mine)
		if Explore.retrofit_eyes(world, defs):   # 0.93: a character who came before this saw the one before's map: their own now, once
			print("explore: the explored map is %s's own now" % world.pc_entity().name)
		var built_seen := Explore.see_known_built(world, defs)   # 0.92.1: the buildings of villages known before the minimap painted them, once
		if built_seen > 0:
			print("explore: %d cells under known villages' buildings marked seen" % built_seen)
		var tt := Time.get_ticks_msec()
		var thumbs := Lands.backfill_thumbs(world, defs, store)   # 0.92.1: the world map's lands drawn from their real ground: those left before, once
		if thumbs > 0:
			print("lands: %d other lands' ground drawn small in %d ms" % [thumbs, Time.get_ticks_msec() - tt])
	if world != null and not ROUTE_BY_TAP:
		var pc0 := world.pc_entity()
		if pc0.action != null and pc0.action.type == "walk" and not _laying_tile(pc0):
			pc0.action = null  # a route planned by tapping, from before the d-pad (0.74: a tile being laid as you walk is kept)
	var t1 := Time.get_ticks_msec()
	Pathing.grid(world.map)  # built now rather than on the first tap
	# 0.37: the household priorities and what they reach for, loaded and worked out now rather
	# than in the first frame of play (412 ms the first time, on the dev PC).
	for id in world.entity_ids():
		var who = world.entities[id]
		if who.kind == "person" and who.alive and id != world.pc:
			load("res://sim/systems/priorities.gd").of(world, defs, who)   # (pure, and cached for the hour)
			break
	# 0.55: where each tile's look sits in the terrain's atlas (0.4 s on the dev PC, 1 s on a 4x map),
	# worked out here on the loading thread; the screen makes the atlas from it (MapView.planned)
	if _terrain_plan.is_empty():
		_terrain_plan = TileArt.plan_coords(defs, world.map)
	_load_ms = [t1 - t0, Time.get_ticks_msec() - t1]
	if e != null:   # (the early load's own times, and what was left for here after it)
		print("startup: the world loaded while the scripts compiled (data + world %d ms, routes %d ms); %d ms more here" % [e.ms[0], e.ms[1], Time.get_ticks_msec() - t0])
	return true


## 0.40: behind the loading screen, once a frame: wait for the world, then build the screen
## a few steps at a time, then hand over to the title.
func _boot_tick() -> void:
	if _boot_task >= 0:
		if not WorkerThreadPool.is_task_completed(_boot_task):
			return
		WorkerThreadPool.wait_for_task_completion(_boot_task)
		_boot_task = -1
		if not _fatal.is_empty():
			_booting = false
			boot.finished()
			_show_fatal(String(_fatal[0]), String(_fatal[1]))
			return
		_boot_steps = _build_steps()
		_boot_total = _boot_steps.size()
		_boot_ms = Time.get_ticks_msec()
		return   # the screen starts next frame: this one has waited on the thread
	var f0 := Time.get_ticks_msec()
	while not _boot_steps.is_empty():
		var step: Callable = _boot_steps.pop_front()
		var s0 := Time.get_ticks_msec()
		step.call()
		_step_ms.append("%s %d" % [step.get_method().trim_prefix("_build_"), Time.get_ticks_msec() - s0])
		if Time.get_ticks_msec() - f0 >= BOOT_FRAME_MS:
			return
	_booting = false
	print("startup: data + world %d ms, routes %d ms, screen %d ms (%s), playable at %d ms" % [_load_ms[0], _load_ms[1], Time.get_ticks_msec() - _boot_ms, ", ".join(_step_ms), Time.get_ticks_msec()])
	boot.finished()


## 1.1 (startup_bar): how far the screen's building has got behind the title, 0..1 (the loading
## screen's bar reads it): 0 while the world loads, then a share a building step.
func boot_progress() -> float:
	if not _booting:
		return 1.0
	if _boot_total <= 0:
		return 0.0
	return 1.0 - float(_boot_steps.size()) / float(_boot_total)


## 0.46: a tap or a key lands between steps: the step under way (Sim.step_some) finishes first,
## so whatever the tap does to the world happens as it did when a frame's step was whole.
func _input(event: InputEvent) -> void:
	if event is InputEventScreenTouch:   # 0.79: which fingers are down (the runaway clock's guard: `_runaway_guard`)
		if event.pressed:
			_touches[event.index] = true
		else:
			_touches.erase(event.index)
			if _touches.is_empty() and hud != null and hud.pad.held:
				hud.pad.release()   # no finger is down: a pad still held lost its lift on the way (it is sent here first)
	if _step != null and event.is_pressed() and (event is InputEventMouseButton or event is InputEventScreenTouch or event is InputEventKey):
		_finish_step()


# --- 0.79: the runaway clock --------------------------------------------------------------------
# The designer: "occasionally I've had the game keep running even though I wasn't pressing the dpad
# and didn't have wait or build toggled". Their save: woke at 04:52, ate, drank, then ~4.5 game
# hours ran with no action of theirs. Every frame that would run time must have a live cause: the
# toggle on (the player's, or a fight's: `_fight_auto` turns it on where it shows), the pad held
# with a finger actually down (where the device has a touchscreen), or a step finishing after the
# thumb lifted, for at most FINISH_MOST_MS (a plain step is under a second and a half; a tile being
# laid as you walk can be hours of labour: it is left owed, as a card leaves it, for the pad or the
# toggle to carry on). With none, time stops, and one `RUNAWAY` line says what was holding it.
var _touches := {}           # screen touches down: index -> true (from _input)
var touch_guard := -1        # (tools: 1 the touch test on, 0 off; -1 on where there's a touchscreen)
var _finish_since := -1      # ms since a step has been finishing alone
var runaways := 0            # (for the checks)
const FINISH_MOST_MS := 4000
## 0.85 (playtest: "'Time stops with the tile half laid' every time I lay a path while walking for no
## reason"; the phone's log: a tapped step onto a tile being laid, a quarter hour of labour or more
## with a tree to clear, ran past FINISH_MOST_MS every time): a tile being laid finishes, as a step
## does, for up to `lay_most_ms` (the tile's own labour bounds it; the guard still catches a runaway).
var lay_most_ms := 30000   # (a var: the runaway check shortens it)
## 0.86 (playtest, again: "Time stops with the tile half laid", carrying a part-loaded cart): two causes.
## (1) Held, the pad asks for the next step as soon as a tile is stepped onto (the walk's path is empty
## while its labour is owed), so a lift then left a step queued behind the tile: the finish laid the
## tile, walked on (at the cart's pace) and laid the next tile too, twice the labour and a tile the
## player never asked for. A lift now drops the queued step: only the tile underfoot is finished
## (_on_pad_released). (2) lay_most_ms is real time, but the tile's labour is game time, and how much
## game time a real second carries falls with a slow frame (a big world on the phone), a tired pace
## (Needs.work_capacity) or a tree to clear first: a tile under way is let finish for as long as its own
## labour (`_finish_owed`, game seconds, set when it is first seen owed) plus a little, whatever the
## frame rate; the guard still stops a finish past that, or one owing more than LAY_MOST_GAME.
var _finish_game := -1       # the game time the finish began
var _finish_owed := -1       # game seconds the tile under way was let (-1: none seen yet)
const LAY_MOST_GAME := 12 * 3600   # a tile owing more than this is no tile: the real-time bound alone
const LAY_SLACK_GAME := 120


func _touch_known() -> bool:
	return touch_guard == 1 or (touch_guard == -1 and DisplayServer.is_touchscreen_available())


func _touch_down() -> bool:
	return not _touches.is_empty() or Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT)


func _runaway_guard(pc) -> void:
	# (where the device has no touchscreen, the tools and checks drive the clock by calling the
	# handlers themselves, with no button pressed and no finger: the guard is the phone's)
	if not holding or not _touch_known() or _sleeping or not _night.is_empty() or not _busy.is_empty() or _in_arena():
		_finish_since = -1
		return
	var now := Time.get_ticks_msec()
	var toggled: bool = hud.hold_button.button_pressed
	var touching: bool = _pad_held and _touch_down()
	if toggled or touching:
		_finish_since = -1
		return
	var why := ""
	if _pad_held:
		why = "the pad held with no finger down"
	elif _finishing_step:
		if _finish_since < 0:
			_finish_since = now
			_finish_game = world.time
			_finish_owed = -1
		if _laying_tile(pc) and _finish_owed < 0:   # 0.86: the tile's own labour, in game time
			_finish_owed = world.time - _finish_game + Movement.seconds_left(world, defs, pc)
		if now - _finish_since < (lay_most_ms if _laying_tile(pc) else FINISH_MOST_MS):
			return
		if _laying_tile(pc) and _finish_owed <= LAY_MOST_GAME and world.time - _finish_game <= _finish_owed + LAY_SLACK_GAME:
			return
		why = "a step finishing for %d ms" % (now - _finish_since)
	else:
		why = "nothing holding it"
	runaways += 1
	print("RUNAWAY %s: %s" % [why, _clock_state(pc)])
	_finish_since = -1
	if _pad_held:
		if hud.pad.held:
			hud.pad.release()   # (emits released: _on_pad_released)
		else:
			_on_pad_released()
		if not _finishing_step:
			return
	var laying: bool = _laying_tile(pc)
	var singing: bool = laying and pc.action.has("thorn")   # 1.1: a tree half sung into a thornwall
	_finishing_step = false
	_tap_owed = Vector2i.ZERO
	holding = false
	_catch_up()
	if laying:
		hud.toast("Time stops with the tree half sung: tap the toggle to carry on." if singing else "Time stops with the tile half laid: tap the toggle to carry on.", Palette.TEXT, 4.0)
	if dirty:
		_save_async()


## 0.79: the clock's state in one line, for the RUNAWAY and CLOCK lines.
func _clock_state(pc) -> String:
	var a = pc.action if pc != null else null
	var act := "none" if a == null else "%s%s%s%s" % [a.type, " dir" if a.has("dir") else "", " lay" if a.has("lay") else "", " path %d" % a.path.size() if a.has("path") else ""]
	return "game %s, holding %s, pad_held %s dir %s, finishing %s, toggle %s, touches %d, mouse %s, touch_known %s, action %s, run_to +%d, step %s, sheet %s, fight %s, watch %s" % [
			"day %d %02d:%02d" % [Clock.day(world.time), Clock.hour(world.time), Clock.minute(world.time)], holding, _pad_held, _pad_dir, _finishing_step,
			hud.hold_button.button_pressed, _touches.size(), Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT), _touch_known(), act,
			maxi(0, _run_to - world.time), _step != null, sheet != null and sheet.visible, _fight_near(pc) if pc != null else false, _run_watch]


func _notification(what: int) -> void:
	if _booting:   # 0.40: nothing to pause or save yet (the world is loading or the screen being built)
		if what == NOTIFICATION_WM_CLOSE_REQUEST:
			get_tree().quit()
		return
	match what:
		NOTIFICATION_APPLICATION_PAUSED, NOTIFICATION_APPLICATION_FOCUS_OUT:
			_touches.clear()   # 0.79: no lift will come for a finger down as the app goes
			if hud != null:
				_stop_time()  # backgrounding the app pauses the world (design 3)
			holding = false
			if world != null and dirty:
				_save_now()
			elif store != null:
				store.flush()
		NOTIFICATION_WM_CLOSE_REQUEST:
			if world != null and dirty:
				_save_now()
			elif store != null:
				store.flush()
			get_tree().quit()


## Frame timing (0.28, playtest: "the game snaps/rubber bands on regular intervals"): a slow
## frame says where its time went, to the log (adb logcat on the phone). Cheap when quiet.
var _perf_save := 0.0
var _perf_last := 0
## 0.72.1 (the phone's 20 minutes of walking: one line at most every 150 ms hid how many frames
## were slow): a line a second while time runs or a frame was slow, `PERF sec: ...`: the frames,
## those that ran time, the ticks, the frames over SLOW_FRAME_MS of our own work and those whose
## interval missed a refresh (over MISSED_MS), the worst of each, the mean ms a frame of each part,
## and the simulation's costliest parts summed over the second (names of who took a turn left out).
const SLOW_FRAME_MS := 14.0
const MISSED_MS := 20.0
var _sec := {}
var _sec_parts := {}
var _sec_t0 := 0
## 0.99.1 (the phone's crash coming home from a trip, 2026-12-23: native memory grew ~15 MB a
## real minute while time ran on the phone, flat while it stood, and flat on the dev PC drawing the
## same world): every MEM_LOG_MS of real time, one line in the log (godot.log outlives a crash)
## with the engine's own count of memory, objects, and video memory, and the game time, so the
## next long session shows whether the growth is the game's or the driver's. Nothing else.
const MEM_LOG_MS := 120000
var _mem_log_at := 0

func _process(delta: float) -> void:
	if map_view != null:
		map_view.paint_more()   # 0.42: the far rows of the map, a band a frame after the first painting
	if Time.get_ticks_msec() >= _mem_log_at:
		_mem_log_at = Time.get_ticks_msec() + MEM_LOG_MS
		print("MEM %d s: static %.1f MB (peak %.1f), objects %d, nodes %d, orphans %d, video %.1f MB, game %s" % [Time.get_ticks_msec() / 1000,
				OS.get_static_memory_usage() / 1048576.0, OS.get_static_memory_peak_usage() / 1048576.0,
				int(Performance.get_monitor(Performance.OBJECT_COUNT)), int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT)),
				int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT)), Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED) / 1048576.0,
				str(world.time) if world != null else "-"])
	if _booting:
		_boot_tick()
		return
	if trial and is_instance_valid(title) and not title.back_pressed.is_connected(_on_title_back):
		title.back_pressed.connect(_on_title_back)   # 0.98 (npe_switch): the title's "Back to my world"
	if _new_world_due and hud != null and not is_instance_valid(title):   # 0.51: after the title, the new world
		_new_world_due = false
		_open_new_world(false)
	if _begin_due and hud != null and not is_instance_valid(title) and new_world == null and _cross.is_empty():   # 0.94: after the title, begin again
		_open_begin_again()
	if _appr_due_check and hud != null and world != null and not is_instance_valid(title) and new_world == null and _cross.is_empty() \
			and not _in_dream() and not _in_arena() and not (sheet != null and sheet.visible) and not _between_up():   # 0.99: the apprenticeship left unchosen
		_appr_due_check = false
		_after_dream()
	var p0 := Time.get_ticks_usec()
	if store != null:
		# 0.49: an autosave's snapshot taken while time stands still goes on a slice a frame
		# (Store.save_async sliced); a frame that may change the world finishes it first.
		if store.snapshotting() and (world == null or hud == null):
			store.finish_snapshot()
		elif store.snapshotting() and _world_may_change():
			# 0.79 (perf079: the phone's 70-80 ms frames as a job began): taking up a job saves and
			# starts the clock in one touch, so the sliced snapshot begun by the one was taken whole
			# here, on the frame time ran. Now it is let go: it would be stale within the second, and
			# the world stays `dirty` for the next save (time stopping, the autosave, the app leaving
			# the screen). What is on disk is the last whole save, as with any save not yet made.
			store.drop_snapshot()
			dirty = true
			_save_wanted = true   # (0.79: made again at the next stop)
		var ps := Time.get_ticks_usec()
		store.poll(SNAP_SLICE_USEC)
		_perf_snap = (Time.get_ticks_usec() - ps) / 1000.0
	if world == null or hud == null:
		return
	if not _cross.is_empty():
		_cross_tick()   # 0.79: going to another map: the worker has the world; nothing else touches it
		return
	if dirty and store != null and not store.snapshotting() and (_save_wanted or Time.get_ticks_msec() - _saved_msec >= SAFETY_NET_MSEC) \
			and _night.is_empty() and not _world_may_change():
		_save_async()   # 0.79: a save asked for while time ran, or the safety net, now that it stands still
	if not _night.is_empty():
		_night_tick(delta)   # 0.46: the night runs a slice a frame under the tent; the map waits
		return
	if not _busy.is_empty() and _step == null and _run_to <= world.time and Commands.advance_some(world, defs, int(_busy.end), NIGHT_SLICE_USEC):
		var then: Callable = _busy.then
		_busy = {}
		dirty = true
		_save_async()
		then.call()
	_season_watch()
	if _in_arena():
		arena.frame()   # 0.66: the match's end (0.67.1: and its framing)
	# 0.29: while time stands still, a little of the simulation's groundwork each few
	# frames (see AI.prewarm), so it isn't paid for in the middle of a walk.
	_idle_frames = _idle_frames + 1 if not (_pad_held or hud.hold_button.button_pressed or _sleeping) else 0
	if _idle_frames > 20 and _idle_frames % (1 if _warming else 45) == 0:
		_warming = AI.prewarm(world, defs)
	_perf_save = _perf_snap   # (0.49: the snapshot's slice, if any, counts as the frame's save)
	var p_sim := 0.0
	var p_ticks := 0
	var p_time0: int = world.time
	var pc0 := world.pc_entity()
	var dir_walk: bool = pc0.action != null and pc0.action.type == "walk" and pc0.action.has("dir")
	# 0.61 (playtest: holding the pad into the water let time run on with no word): the pad's time
	# is for walking. Its step landed (or it pushes at something that won't give), the ticks owed
	# and not yet begun are let go: on a busy world they ran on behind a figure standing still
	# (seconds of game time, and the next step waited for them), while the screen said "Walking".
	if _pad_held and _pad_waits(pc0) and _run_to > world.time:
		_run_to = world.time
	# 0.46: a step (or the ticks owed) left over from the last frame goes on first; until it is
	# done nothing else touches the world (the pad waits a frame).
	var pending: bool = _step != null or _run_to > world.time
	if pending:
		var ps0 := Time.get_ticks_usec()
		if _run_on():
			_ran_out()
			pending = false
		p_sim = (Time.get_ticks_usec() - ps0) / 1000.0
	if pending:
		pass
	elif _pad_held and _pad_dir != Vector2i.ZERO and pc0.alive and not _sleeping:
		if not dir_walk or pc0.action.path.is_empty():  # the next step (or the first)
			_tap_waiting = false   # 0.62.1: the touch has its step
			var was_blocked: bool = dir_walk and bool(pc0.action.get("blocked", false))
			# 0.63: still held from the step before, a raft that grounds stops there with a word (stay_aboard);
			# a fresh press steps off
			if _edge_cross(_pad_dir):
				pass   # 0.79: pushing off the map's edge asks to go on to the next map
			else:
				var why := _apply({"type": "walk_dir", "dx": _pad_dir.x, "dy": _pad_dir.y, "stay_aboard": dir_walk})
				if why != "" and not was_blocked:   # 0.61: walked up to water or a wall, it says so (not only on a fresh press)
					hud.toast(why, Palette.MUTED, 1.5)
	elif dir_walk and _finishing_step and (not pc0.action.path.is_empty() or pc0.action.has("lay")) and pc0.alive and not _sleeping:
		holding = true  # the last step finishes (a tap on the pad is one step)
	elif dir_walk and _finishing_step and _tap_owed != Vector2i.ZERO and pc0.alive and not _sleeping:
		var owed := _tap_owed   # 0.62.1: a tap that came while the last step landed: its own step now
		_tap_owed = Vector2i.ZERO
		if _apply({"type": "walk_dir", "dx": owed.x, "dy": owed.y}) == "" and pc0.action != null and not pc0.action.path.is_empty():
			holding = true
	elif dir_walk and not _pad_held and pc0.action.has("lay") and not _finishing_step:
		pass   # 0.74 (playtest: "Autumn notification interrupted and reset my road progress"): a tile laid as you walk, left owing when time stopped (a card, a sheet, the toggle): kept, the Build toggle (or the pad) carries it on
	elif dir_walk and not _pad_held:
		_hold_world()
		pc0.action = null  # the step is done, or a walk left over from a save
		if _finishing_step:
			_finishing_step = false
			holding = hud.hold_button.button_pressed   # (0.79: no save on the pad's lift: the save policy, above)
	# 0.61 (playtest: holding the pad into the water let time run on): pushing at something
	# that won't give (water, rock, the map's edge, a shut door) runs no time; the status line
	# and a toast say "Can't go that way". Turning the thumb walks on. Nor between steps: a step
	# landed asks for the next on the next frame.
	_runaway_guard(pc0)   # 0.79
	var pushing: bool = _pad_held and _pad_waits(world.pc_entity())
	if not pending:
		_fight_auto(pc0)   # 0.70: a fight in sight runs the clock by itself
	if holding and not pushing and not _sleeping and _busy.is_empty() and (world.pc_entity().alive or _in_arena()):
		# The clock: the design's rate, or, with a fight on or a hostile near, slow enough
		# that a combat round takes combat.real_seconds_per_round (a fight at the design
		# rate would be over in a fraction of a second).
		var rate: float = defs.config.clock.game_minutes_per_real_second * 60.0
		# 0.28 (playtest: "combat is incredibly slow, like time slows down to a crawl"): only while
		# the player is in the fight itself, not whenever something hostile is merely near (a
		# wolf in sight used to slow walking thirty-fold: there was no running from it), and
		# four rounds a second, not one. real_seconds_per_round 0 means no slowing at all.
		var per_round: float = float(defs.config.combat.real_seconds_per_round)
		if per_round > 0.0 and _fight_near(pc0):   # 0.62.1: and while their side fights within sight
			rate = minf(rate, float(defs.config.combat.round_seconds) / per_round)
		if per_round > 0.0 and _in_arena():   # 0.66: a match runs at a fight's pace throughout (you fallen too)
			rate = float(defs.config.combat.round_seconds) / per_round
		_acc += delta * rate
		var ticks := mini(int(_acc / Sim.TICK), MAX_TICKS_PER_FRAME)
		if ticks > 0:
			_acc = fmod(_acc, Sim.TICK) if ticks == MAX_TICKS_PER_FRAME else _acc - ticks * Sim.TICK
			# 0.43 (playtest: "after talking, wait should toggle off, like with everything else"):
			# a talk the player began (lead) ends the toggle too. A talk someone else began while
			# the player waited doesn't: the waiting was the player's own.
			var job: bool = pc0.action != null and (pc0.action.type in ["work", "build", "experiment", "study", "write", "unmake", "lay_path", "channel", "pitch", "tutor", "force_chest"]   # (0.86, playtest: "I taught Brida magic - the wait stayed toggled on": the player's own lesson given, however it ends)
					or (pc0.action.type == "chat" and bool(pc0.action.get("lead", false))) or (pc0.action.type == "walk" and pc0.action.has("sail")))   # (0.77: a longship's voyage)
			var taught: bool = _teacher_of(pc0) != null
			var ps := Time.get_ticks_usec()
			# 0.46: the frame's ticks run a slice at a time (Sim.step_begin/step_some: the same
			# steps as the "advance" command); what is not done this frame goes on the next.
			_run_to = mini(maxi(_run_to, world.time) + ticks * Sim.TICK, world.time + MAX_TICKS_PER_FRAME * Sim.TICK)
			if _run_watch.is_empty():
				_run_watch = {"job": job, "taught": taught, "fight": _fight_near(pc0), "lay": _laying_tile(pc0) and not _pad_held and not _finishing_step}   # (0.74: a tile laid as you walk, carried on by the toggle)   # (0.50.3: and a fight the player is in; 0.62.1: or their side's, in sight)
			dirty = true
			if not pending and _run_on():   # (a frame that went on with last frame's ticks has had its share)
				_ran_out()
			p_sim += (Time.get_ticks_usec() - ps) / 1000.0   # (0.47: with the frame's run of last frame's ticks, not instead of it)
			p_ticks = ticks
		# (0.79: no autosave while time runs: the save policy, at AUTOSAVE's place above)
	if Sim.in_night(_step) and _night.is_empty():
		_owed_night()   # 0.74: their AI lay them down (a break): the night shown, run on a slice a frame
	var pm := Time.get_ticks_usec()
	map_view.name_band = hud.map_band()   # 0.60: names only where the map shows, never in the HUD's gaps
	map_view.refresh()
	var p_map := (Time.get_ticks_usec() - pm) / 1000.0
	var _pt := Prof.t()
	_announce_events()
	_pt = Prof.lap("main announce", _pt)
	_skill_floaters()
	_pt = Prof.lap("main skills", _pt)
	var pc := world.pc_entity()
	if pc.alive and pc.action != null and pc.action.type == "sleep" and not _sleeping and not _down_in_fight(pc):
		_on_sleep()  # collapsed from exhaustion: sleep is still the one jump
	var ph := Time.get_ticks_usec()
	# 0.46 (speed: ~5 ms a frame on the dev PC with the player's 63): the words and chips every third
	# frame (20 a second), and on the frame after any command.
	if _hud_due or Engine.get_process_frames() % 3 == 0:
		_hud_due = false
		_refresh_hud()
	var p_hud := (Time.get_ticks_usec() - ph) / 1000.0
	var total := (Time.get_ticks_usec() - p0) / 1000.0
	frame_ms = [total, p_sim, p_map, p_hud, _perf_save]
	if not PerfLog.on:
		return   # 0.79: the Performance log off (the menu): nothing more
	if (total > 20.0 or delta > 0.040) and Time.get_ticks_msec() - _perf_last > 150:
		_perf_last = Time.get_ticks_msec()
		print("PERF frame %.0f ms (delta %.0f): sim %.1f (%d ticks%s%s), save %.1f, map %.1f, hud %.1f, rest %.1f" % [total, delta * 1000.0, p_sim, p_ticks,
				", hour" if world.time / 3600 != p_time0 / 3600 else "", ", day" if world.time / 86400 != p_time0 / 86400 else "",
				_perf_save, p_map, p_hud, total - p_sim - _perf_save - p_map - p_hud])
		var parts: Array = Sim.PROF.keys()
		parts.sort_custom(func(x, y): return int(Sim.PROF[x]) > int(Sim.PROF[y]))
		var top := PackedStringArray()
		for k in parts.slice(0, 6):
			top.append("%s %.1f" % [k, int(Sim.PROF[k]) / 1000.0])
		for k in Sim.NAMED:   # 0.79: who took the long turns (Sim._lap_turn), after the parts
			top.append("%s %.1f" % [k, int(Sim.NAMED[k]) / 1000.0])
		print("PERF   sim: " + ", ".join(top))
	_perf_second(total, delta * 1000.0, p_sim, p_ticks, p_map, p_hud, _perf_save)
	Sim.PROF.clear()
	Sim.NAMED.clear()
	Sim.profiling = true


## 0.79.2 (designer: "jerky as hell in the village"): the Settings speed tests (PerfLog.tests),
## view only. Low-res draws the screen at the game's own size and stretches it; the rest switch
## off the view's own parts through Features.off (the names map_view and map_fx already read).
const _FX_PARTS := ["fx life", "fx weather", "fx smoke"]
func apply_speed_tests() -> void:
	var root := get_tree().root
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_VIEWPORT if PerfLog.test_on("low_res") else Window.CONTENT_SCALE_MODE_CANVAS_ITEMS
	OS.low_processor_usage_mode = not PerfLog.test_on("no_idle_sleep")
	if PerfLog.test_on("no_lights"):
		Features.off["lights"] = true
	else:
		Features.off.erase("lights")
	for k in _FX_PARTS:
		if PerfLog.test_on("no_fx"):
			Features.off[k] = true
		else:
			Features.off.erase(k)
	MapView.LIGHTMAP = not PerfLog.test_on("real_lights")   # 0.79.3
	RenderingServer.viewport_set_measure_render_time(get_viewport().get_viewport_rid(), PerfLog.on)


## 0.79 (designer): the PERF log on or off (the menu's "Performance log", view/perf_log.gd).
## On: as before (on the phone, or with --perf-view, Prof's view parts too). Off: no laps, no
## lines, no tallies: `_process` reads the one bool.
func set_perf_log(v: bool) -> void:
	PerfLog.on = v
	_prof_view_only = v and (OS.has_feature("android") or "--perf-view" in OS.get_cmdline_user_args())
	Prof.on = _prof_view_only   # 0.79 (costs079): the map's, the HUD's and the effects' parts for the PERF view line (_perf_second); off while the simulation runs: its deep laps cost the phone ~5% (tools/feature_costs079 has them)
	Sim.profiling = v
	Sim.PROF.clear()
	Sim.NAMED.clear()
	Prof.acc.clear()
	Prof.calls.clear()
	_sec = {}
	_sec_parts = {}
	RenderingServer.viewport_set_measure_render_time(get_viewport().get_viewport_rid(), v)   # 0.79.2: the drawing's own time


## 0.72.1: the frame into the second's tally, and the second's line when it is up (see SLOW_FRAME_MS).
## 0.79 (costs079: what each feature costs, from the phone): the line carries every part of the
## simulation over PERF_PART_MS in the second (not the top eight), and a `PERF view:` line follows
## it with the profiler's (Prof) parts: the map's layers, the HUD's, the effects' drawing and the
## think's scorers. scripts/perf_by_feature.py reads both into the feature table.
const PERF_PART_MS := 0.1
func _perf_second(total: float, dt: float, p_sim: float, p_ticks: int, p_map: float, p_hud: float, p_save: float) -> void:
	var now := Time.get_ticks_msec()
	if _sec.is_empty():
		_sec = {"n": 0, "run": 0, "ticks": 0, "slow": 0, "missed": 0, "worst": 0.0, "worst_dt": 0.0, "sim": 0.0, "map": 0.0, "hud": 0.0, "save": 0.0, "rest": 0.0}
		_sec_t0 = now
	_sec.n += 1
	if p_ticks > 0 or p_sim > 0.0:
		_sec.run += 1
	_sec.ticks += p_ticks
	if total > SLOW_FRAME_MS:
		_sec.slow += 1
	if dt > MISSED_MS:
		_sec.missed += 1
	_sec.worst = maxf(_sec.worst, total)
	_sec.worst_dt = maxf(_sec.worst_dt, dt)
	_sec.sim += p_sim
	_sec.map += p_map
	_sec.hud += p_hud
	_sec.save += p_save
	_sec.rest += total - p_sim - p_save - p_map - p_hud
	# 0.79.2: what the drawing costs (the renderer's own clocks and counts, last frame's)
	var vp := get_viewport().get_viewport_rid()
	_sec["rcpu"] = float(_sec.get("rcpu", 0.0)) + RenderingServer.viewport_get_measured_render_time_cpu(vp)
	_sec["rgpu"] = float(_sec.get("rgpu", 0.0)) + RenderingServer.viewport_get_measured_render_time_gpu(vp)
	_sec["calls"] = int(_sec.get("calls", 0)) + int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))
	_sec["objs"] = int(_sec.get("objs", 0)) + int(Performance.get_monitor(Performance.RENDER_TOTAL_OBJECTS_IN_FRAME))
	_sec["prims"] = int(_sec.get("prims", 0)) + int(Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME))
	for k in Sim.PROF:   # (0.79: the keys carry no names now: Sim._lap_turn)
		_sec_parts[k] = int(_sec_parts.get(k, 0)) + int(Sim.PROF[k])
	if now - _sec_t0 < 1000:
		return
	if _sec.run > 0 or _sec.missed > 0:
		var n := float(_sec.n)
		print("PERF sec: %d frames (%d ran time, %d ticks), %d over %.0f ms (worst %.0f), %d missed a refresh (worst delta %.0f); mean ms sim %.1f, map %.1f, hud %.1f, save %.1f, rest %.1f; sim parts: %s" % [
				_sec.n, _sec.run, _sec.ticks, _sec.slow, SLOW_FRAME_MS, _sec.worst, _sec.missed, _sec.worst_dt,
				_sec.sim / n, _sec.map / n, _sec.hud / n, _sec.save / n, _sec.rest / n, _perf_parts(_sec_parts)])
		if Prof.on:
			print("PERF view: %d frames; parts: %s" % [_sec.n, _perf_parts(Prof.acc)])
	if _sec.run > 0 or _sec.missed > 0:
		var m := float(_sec.n)
		var lit := 0
		for pair in map_view._lights:
			if pair[1].enabled:
				lit += 1
		print("PERF draw: %d frames, fps %.0f; mean ms render cpu %.1f gpu %.1f; draw calls %.0f, objects %.0f, primitives %.0f; lights lit %d; screen %s; tests %s" % [
				_sec.n, Engine.get_frames_per_second(), float(_sec.get("rcpu", 0.0)) / m, float(_sec.get("rgpu", 0.0)) / m,
				float(_sec.get("calls", 0)) / m, float(_sec.get("objs", 0)) / m, float(_sec.get("prims", 0)) / m, lit,
				str(get_viewport().get_visible_rect().size * get_tree().root.content_scale_factor) + " of " + str(DisplayServer.window_get_size()),
				",".join(PerfLog.tests.keys()) if not PerfLog.tests.is_empty() else "none"])
	if Prof.on:
		Prof.acc.clear()
		Prof.calls.clear()
	_sec = {}
	_sec_parts = {}


## 0.79: "name ms, name ms, ..." for the parts over PERF_PART_MS, the costliest first.
static func _perf_parts(acc: Dictionary) -> String:
	var parts: Array = acc.keys().filter(func(k): return int(acc[k]) >= PERF_PART_MS * 1000.0)
	parts.sort_custom(func(x, y): return int(acc[x]) > int(acc[y]))
	var out := PackedStringArray()
	for k in parts:
		out.append("%s %.1f" % [k, int(acc[k]) / 1000.0])
	return ", ".join(out)


## 0.16 (playtest): what the player's own practice earns, as a whisper over their head (tiny,
## brief, so it doesn't drown the floaters that matter); a whole new level says so properly.
const XP_PER_LEVEL := 100.0   # how the screen counts a level (the simulation keeps levels as fractions)
var _skills_seen := {}
var _skills_of := -1

## 0.60 (playtest: a lesson's "+1 farming xp" whispers came every few frames and stacked into
## a garbled double line): one whisper a skill at most every XP_WHISPER_MS, its gains summed.
const XP_WHISPER_MS := 1500
var _xp_said_at := {}   # skill -> ticks msec of its last whisper

func _skill_floaters() -> void:
	var pc := world.pc_entity()
	if _skills_of != pc.id or _sleeping or not pc.alive:  # a new character, or a night's jump: start counting afresh
		_skills_of = pc.id
		_skills_seen = pc.skills.duplicate()
		return
	for sk in pc.skills:
		var now: float = float(pc.skills[sk])
		var was: float = float(_skills_seen.get(sk, now))
		if now - was < 0.01 and int(floorf(now)) == int(floorf(was)):  # building and lessons earn a drip a tick: wait for a hundredth
			if not _skills_seen.has(sk):
				_skills_seen[sk] = now
			continue
		var level_up := int(floorf(now)) > int(floorf(was))
		if not level_up and Time.get_ticks_msec() - int(_xp_said_at.get(sk, -XP_WHISPER_MS)) < XP_WHISPER_MS:
			continue   # 0.60: summed into the next whisper
		_skills_seen[sk] = now
		var label: String = defs.get_def("skills", sk).label
		if level_up:
			map_view.float_text(pc.id, "%s %d" % [label, int(floorf(now))], Palette.GOOD)
			hud.toast("%s: level %d." % [label, int(floorf(now))], Palette.PROGRESS, 4.0, "level")   # 0.88 (playtest: "Level up notifications in blue, not red")   # 0.68: several skills' level-ups share one line of the stack
		else:
			# 0.24 (playtest: "0.01 xp is a bit depressing"): a level is XP_PER_LEVEL xp, so an hour's practice reads +10.
			_xp_said_at[sk] = Time.get_ticks_msec()
			map_view.float_text(pc.id, "+%d %s xp" % [maxi(1, roundi((now - was) * XP_PER_LEVEL)), label.to_lower()], Palette.ON_MAP, true)


# --- world ---------------------------------------------------------------------------

func _found_world(save := true) -> void:
	var rng := RandomNumberGenerator.new()
	rng.randomize()
	_drop_run()
	world = World.new()
	# 0.56: a world as it comes is on a map made from its seed too, as the new-world flow's is;
	# headless runs (the checks) found on the hand-made map unless asked (`--made-map`)
	var made: bool = DisplayServer.get_name() != "headless" or "--made-map" in OS.get_cmdline_user_args()
	var wseed := rng.randi()
	var cell := NewWorldScreen.default_cell(wseed)   # 0.79: a world of maps; the checks' hand-made map stays a world of one
	world.found(defs, wseed, Time.get_datetime_string_from_system(true) + "Z", true, {"map": "made", "map_seed": Atlas.cell_seed(wseed, cell)} if made else {})
	if made:
		Atlas.begin_world(world, defs, cell)
	if save:
		_saves_held = false
		_save_now()
	else:
		_saves_held = true


# --- 0.51: a new world -----------------------------------------------------------------------
# Shown when there is no world on disk: a first install (after the title, the game having
# loaded behind it) and a debug wipe (after the old world has been moved aside). Until Begin,
# nothing is saved (`_saves_held`): the world in memory is either one held unsaved for the
# screen to be built round, or the wiped one, and neither may be written back. Begin founds
# the chosen world (World.found's opts), saves it and plays; a cancel (after a wipe only)
# founds a world as it comes, as a wipe did before, so the game is never left without one.
# Headless runs (the checks) found as before unless `--new-world` asks for the flow.
var new_world: NewWorldScreen
var _new_world_due := false   # open the flow once the title has gone
var _saves_held := false      # no world on disk that this one may be saved over (yet)
var _wiped_to := ""           # where a wipe moved the old world

func _new_world_wanted() -> bool:
	var args := OS.get_cmdline_user_args()
	return "--new-world" in args or (DisplayServer.get_name() != "headless" and not "--no-new-world" in args)


func _open_new_world(can_cancel: bool) -> void:
	_stop_time()
	if sheet != null and sheet.visible:
		sheet.close()
	var layer := CanvasLayer.new()
	layer.layer = 20   # over the game, its sheets, toasts and the night (under the loading screen's title)
	add_child(layer)
	new_world = NewWorldScreen.new()
	layer.add_child(new_world)
	new_world.build(_insets, defs, can_cancel)
	new_world.begun.connect(_on_new_world_begun)
	new_world.cancelled.connect(_on_new_world_cancelled)


func _on_new_world_begun(opts: Dictionary) -> void:
	# 0.51.1: founded on a worker thread, as the boot's world is (nothing in sim/ touches the
	# scene tree), so the screen's bar keeps moving; the map is drawn after, on this one.
	var utc := Time.get_datetime_string_from_system(true) + "Z"
	var made := {}
	var task := WorkerThreadPool.add_task(func():
		var nw := World.new()
		nw.found(defs, int(opts.get("seed", 0)), utc, true, opts)
		if String(opts.get("cell", "")) != "":
			Atlas.begin_world(nw, defs, String(opts.cell))   # 0.79: its place in the world of maps, the rest summaries
		made["w"] = nw, false, "found a new world")
	for i in range(36000):   # (bounded: ten minutes of frames)
		if WorkerThreadPool.is_task_completed(task):
			break
		await get_tree().process_frame
	WorkerThreadPool.wait_for_task_completion(task)
	var w: World = made.get("w")
	if new_world != null:
		new_world.set_stage("Drawing the map")
		await get_tree().process_frame
		await get_tree().process_frame
	_saves_held = false
	Apprentice.mark_due(w.pc_entity())   # 0.99: chosen after the dream's offer (`_after_dream`)
	_replace_world(w)
	_save_now()
	_close_new_world()
	var home: String = String(opts.get("village_name", ""))
	hud.toast(("Welcome to %s, %s." % [home, world.pc_entity().name]) if home != "" else "Welcome, %s." % world.pc_entity().name, Palette.GOOD, 5.0)
	_dream().offer()   # 0.84 (dream): "Dream first?" (No leaves the new world exactly as founded)
	# 0.99 (apprentice): then the apprenticeship, once the dream is woken from or declined (DreamView's
	# wake and its "No, wake now" call `_after_dream`), before play: the switch (0.98, "Try as a new
	# player") runs this very flow, so a trial meets it too.


func _on_new_world_cancelled() -> void:
	_found_world()
	_replace_world(world)
	_close_new_world()
	hud.toast("A world as it comes was founded." + ((" The old one is in %s" % _wiped_to) if _wiped_to != "" else ""), Palette.MUTED, 6.0)


func _close_new_world() -> void:
	_wiped_to = ""
	if new_world != null:
		var layer := new_world.get_parent()
		var tw := create_tween()
		tw.tween_property(new_world, "modulate:a", 0.0, 0.25)
		tw.tween_callback(layer.queue_free)
		new_world = null


## A save asked for (0.79, the save policy at SAFETY_NET_MSEC): with time standing still, the
## snapshot is taken a slice a frame (SNAP_SLICE_USEC, from _process; 0.49) and let go if the world
## is about to change (_hold_world: asked for again); with time running or a step under way, it is
## made at the next moment time stands still (`_save_wanted`, from _process).
func _save_async() -> void:
	if not _cross.is_empty():
		return   # 0.79: a crossing's worker has the world (it saves at its end)
	if _in_arena():   # 0.66: the bout's world is never saved (and the real one, put aside, was saved on the way in)
		dirty = false
		return
	if _saves_held or _in_dream():   # 0.51: nothing on disk to save over until the new-world flow has founded one (0.84: nor is a dream saved)
		dirty = false
		return
	var still: bool = hud != null and world != null and not _world_may_change()
	if hud != null and world != null and not still:
		_save_wanted = true
		dirty = true
		return
	_hold_world()   # (one under way is of an older world: let go)
	var t := Time.get_ticks_usec()
	store.save_async(world, defs, version, still)   # (no screen yet: whole, as before)
	_perf_save += (Time.get_ticks_usec() - t) / 1000.0
	dirty = false
	_save_wanted = false
	_saved_msec = Time.get_ticks_msec()


func _save_now() -> void:
	if not _cross.is_empty():
		return   # 0.79: a crossing's worker has the world (it saves at its end)
	_finish_step()
	_save_wanted = false
	_saved_msec = Time.get_ticks_msec()
	if _in_arena():   # 0.66
		dirty = false
		return
	if _saves_held or _in_dream():   # 0.51: see _save_async
		dirty = false
		return
	var err := store.save(world, defs, version)
	dirty = err != OK
	if err != OK and hud != null:
		hud.toast("Saving failed: %s. It will try again." % error_string(err), Palette.DANGER)


## 0.66: the Arena is open: `world` is a bout's, and the real one is put aside.
func _in_arena() -> bool:
	return arena != null and arena.active()


## 0.46: the world as the screen runs it: a step can be under way across frames (the bubble's
## minute: Sim.step_some), so anything that changes the world finishes it first.
var _step = null              # a Sim.Step under way, or null
var _run_to := 0              # the game time the frames' ticks run to
var _run_watch := {}          # {job, taught}: the player's state when those ticks were asked for
const SIM_SLICE_USEC := 8000  # the simulation's share of a frame (0.72.1: was 12000; with the map and the HUD's ~6 ms on the phone, a frame of 12 missed the refresh)
const SIM_SLICE_BEHIND_USEC := 12000   # ...and while the clock is more than SLICE_BEHIND_TICKS behind (a busy stretch: the clock keeps its pace, as before)
const SLICE_BEHIND_TICKS := 60
## 0.72.1: what the start of a step has lately taken (a minute's, an hour's: Sim.step_begin runs
## whole), so one isn't begun late in a frame it would carry past its slice (left to the next).
var _est_minute := 0
var _est_hour := 0

var _prof_view_only := false

## Runs on toward `_run_to`, a slice of SIM_SLICE_USEC. True when there.
func _run_on() -> bool:
	if not _prof_view_only:
		return _run_on_sim()
	Prof.on = false
	var r := _run_on_sim()
	Prof.on = true
	return r


func _run_on_sim() -> bool:
	var t0 := Time.get_ticks_usec()
	var slice := SIM_SLICE_BEHIND_USEC if _run_to - world.time > SLICE_BEHIND_TICKS * Sim.TICK else SIM_SLICE_USEC
	while true:
		if _step != null:
			var whole: bool = Sim.step_some(world, defs, _step, maxi(0, slice - (Time.get_ticks_usec() - t0)), slice)
			if not whole and Sim.in_night(_step):
				return false   # 0.74: the player's night under way in the step: a slice a frame, under the night's picture
			if _job_over():
				# the player's job or lesson ended in this step: it is finished now and time
				# stops here (the frame's ticks left over are not run), as the toggle always did
				_finish_step()
				_run_to = world.time
				return true
			if not whole:
				return false
			_step = null
		if world.time >= _run_to:
			return true
		if Time.get_ticks_usec() - t0 >= slice:
			return false
		Sim.skip_idle(world, _run_to)
		var next: int = world.time + Sim.TICK
		var est: int = _est_hour if next % 3600 == 0 else (_est_minute if next % 60 == 0 else 0)
		var used := Time.get_ticks_usec() - t0
		if used >= Sim.DEFER_AFTER_USEC and used + est > slice:
			return false   # (the next frame begins with it; skip_idle again then skips nothing)
		var tb := Time.get_ticks_usec()
		_step = Sim.step_begin(world, defs)
		if next % 3600 == 0:
			_est_hour = (_est_hour + Time.get_ticks_usec() - tb) / 2
		elif next % 60 == 0:
			_est_minute = (_est_minute + Time.get_ticks_usec() - tb) / 2
	return true


## Whether what the frames' ticks were asked for ended: a job the player was at, or a lesson,
## with the Wait toggle on (then time stops: `_ran_out`).
func _job_over() -> bool:
	if _run_watch.is_empty() or not hud.hold_button.button_pressed or _pad_held:
		return false
	var pc := world.pc_entity()
	return (bool(_run_watch.get("job", false)) and pc.action == null) or (bool(_run_watch.get("lay", false)) and not _laying_tile(pc)) or (bool(_run_watch.get("taught", false)) and _teacher_of(pc) == null) \
			or (bool(_run_watch.get("fight", false)) and _fight_lulled(pc))


## 0.62.1 (the player's day-235 raid: the household fought the Redbank band four tiles off for
## fourteen minutes, the clock at full speed and the toggle saying Wait): a fight the player is in,
## or one of their side's within sight (Combat.side_fight). The clock slows for it, the toggle
## says Fight, and the Wait toggle goes off when it is over.
func _fight_near(pc) -> bool:
	return pc.alive and (Combat.in_combat(world, pc) or not Combat.side_fight(world, pc, true).is_empty())


## 0.70 (playtest: "fights are still a weird combination of wait and fight, like I have to click
## wait sometimes to start fighting"): a fight runs itself. Once one is in sight (`_fight_near`) the
## clock runs at a fight's pace with no tap (the toggle goes on as if tapped: `_fight_auto`), and it
## stops only when no fight has been in sight for FIGHT_LULL game seconds, so a lull while the band
## regroups or loots doesn't stop it. Tapping it off pauses the fight; it isn't started again until
## the fight has been over that long.
const FIGHT_LULL := 120
var _fight_last_at := -1      # the game time a fight was last in sight (for the lull)
var _fight_paused := false    # the player tapped the clock off in a fight


func _fight_lulled(pc) -> bool:
	if _fight_near(pc):
		_fight_last_at = world.time
		return false
	return _fight_last_at < 0 or world.time < _fight_last_at or world.time - _fight_last_at >= FIGHT_LULL


## The fight starts the clock by itself: on the player's own screen (no sheet, title, new world,
## sleep, night or Arena over it), not on Flee (the pad is theirs to run with), not after the
## player paused it.
func _fight_auto(pc) -> void:
	if holding or _pad_held or _sleeping or not _busy.is_empty() or _in_arena() or not pc.alive or pc.in_break:
		return
	if is_instance_valid(title) or new_world != null or (sheet != null and sheet.visible) or _between_up():   # (1.0: nor under the screens before the dream)
		return
	if not _fight_near(pc):
		if _fight_paused and _fight_lulled(pc):
			_fight_paused = false
		return
	_fight_last_at = world.time
	if _fight_paused or String(pc.stance.get("intent", "")) == "flee":
		return
	print("CLOCK a fight in sight starts the clock: %s" % _clock_state(pc))   # 0.79: in the phone's log (the runaway clock)
	hud.hold_button.button_pressed = true   # (emits toggled: _on_hold_started joins the side's fight)


## 0.62.1: [one of the player's side, the foe they fight] for words, the player left out; [] if
## only the player is in it.
func _side_pair(pc, foes: Array) -> Array:
	for o in foes:
		var t = world.entities.get(int(o.combat.get("target", -1)))
		if t != null and t != pc and t.alive and t.kind == "person":
			return [t, o]
		for x_id in o.combat.get("engaged_by", []):
			var x = world.entities.get(int(x_id))
			if x != null and x != pc and x.alive and x.kind == "person" and Combat.same_side(world, x, pc):
				return [x, o]
	return []


const FIGHT_TOAST_GAP := 600   # 0.62.1: game seconds without a fight in sight before a new one is told
var _fight_seen_at := -1       # the game time a fight was last in sight (the screen's, not saved)
## 0.83.2 (the designer: "when a fight starts, if there are no enemies on screen, zoom out"): as the
## player's fight begins (Combat.in_combat turns true), its foes (whoever they fight, anyone hostile to
## them near, their side's foes) are looked for on the screen, and the map zooms out until one shows
## (map_view.fight_zoom_out); as it ends, the zoom goes back unless they changed it.
var _was_fighting := false

func _fight_zoom(pc, fighting: bool, hostiles: Array, side: Array) -> void:
	if fighting == _was_fighting:
		return
	_was_fighting = fighting
	if not fighting:
		map_view.fight_zoom_back()
		return
	var tiles := []
	var t = world.entities.get(int(pc.combat.get("target", -1)))
	for o in ([t] if t != null else []) + hostiles + side:
		if o != null and o.alive and o.pos != null and not tiles.has(o.pos):
			tiles.append(o.pos)
	map_view.fight_zoom_out(tiles)


var _fight_toast_owed := false


## 0.62.1: once a fight comes into sight that the player isn't in by their own choice: a toast.
func _fight_toast(pc, fighting: bool, foes: Array) -> void:
	if not fighting and foes.is_empty():
		return
	if _fight_seen_at < 0 or world.time < _fight_seen_at or world.time - _fight_seen_at > FIGHT_TOAST_GAP:
		_fight_toast_owed = not fighting or bool(pc.combat.get("watching", false))
	_fight_seen_at = world.time
	if not _fight_toast_owed:
		return
	var pair := _side_pair(pc, foes)
	if pair.is_empty():
		return
	_fight_toast_owed = false
	var raid: bool = pair[1].ai.has("raid")
	var head: String = "Raiders! " if raid else ("%s! " % _cap(EventText.who_words(world, pair[1].id)) if pair[1].kind != "person" else "A fight! ")
	var tail: String = ((" Tap Fight to join." if _fight_paused or String(pc.stance.get("intent", "")) == "flee" else "") if not Combat.in_combat(world, pc) else (" You stand with them." if not holding else ""))
	hud.toast("%s%s is fighting %s.%s" % [head, pair[0].name, EventText.who_words(world, pair[1].id), tail], Palette.DANGER, 4.0)


## The step under way, to its end, now (the ticks still owed go on as before). 0.49: and an
## autosave's snapshot under way, first (it is of the world as it stands).
func _finish_step() -> void:
	if not _cross.is_empty():
		return   # 0.79: a crossing's worker has the world
	_hold_world()
	if _step != null and world != null:
		Sim.step_some(world, defs, _step)
		_step = null


## The frames' ticks are run: what they did to the player's job and lesson.
func _ran_out() -> void:
	dirty = true
	var w: Dictionary = _run_watch
	_run_watch = {}
	# 0.24 (playtest): the lesson is over: the Learn toggle goes off with it.
	if bool(w.get("taught", false)) and _teacher_of(world.pc_entity()) == null and hud.hold_button.button_pressed and not _pad_held:
		_stop_time()
		hud.toast("The lesson is over.", Palette.TEXT, 4.0)
		_save_async()
	# 0.16 (playtest): the job is done, or can't go on (picked clean, out of materials):
	# the toggle goes off with it, so time doesn't run on over nothing.
	if bool(w.get("job", false)) and world.pc_entity().action == null and hud.hold_button.button_pressed and not _pad_held:
		_stop_time()
		_save_async()
		if world.pc_entity().ai.has("sail_end"):   # 0.77: the longship stopped: why
			var why_end := String(world.pc_entity().ai.sail_end)
			world.pc_entity().ai.erase("sail_end")
			var off := _boat_edge(world.pc_entity()) if why_end == "edge" else Vector2i.ZERO
			if off != Vector2i.ZERO and Atlas.crossing_refusal(world, defs, off) == "":
				_ask_cross(off)   # 0.84 (boats): at the map's edge, the next land is asked, as the pad's push off it does
			else:
				hud.toast(Rafts.end_words(why_end, Rafts.word(defs, Rafts.boat_of(world, world.pc_entity()))), Palette.TEXT, 5.0)
	if bool(w.get("lay", false)) and not _laying_tile(world.pc_entity()) and hud.hold_button.button_pressed and not _pad_held:
		_stop_time()   # 0.74: the tile laid as you walk is done (the walk itself is let go next frame)
		_save_async()
	# 0.50.3 (playtest: "after fights end, wait should toggle off like everything else"): a fight
	# the player was in is over (won, fled, or it broke off): the toggle goes off with it.
	if bool(w.get("fight", false)) and not _fight_near(world.pc_entity()) and hud.hold_button.button_pressed and not _pad_held:
		_stop_time()
		_save_async()


## 0.49: an autosave's snapshot taken a slice a frame (Store.save_async sliced) is of the world
## as it stood when asked for, so anything about to change the world finishes it first: every
## command and step (through _finish_step), and the screen's own few writes to the player.
const SNAP_SLICE_USEC := 3000
var _perf_snap := 0.0

func _hold_world() -> void:
	if store != null and store.snapshotting():
		store.drop_snapshot()   # 0.79: let go, not finished whole on this frame (the save policy): made again at the next stop
		dirty = true
		_save_wanted = true


## Whether this frame may change the world: time running or about to, a step or ticks owed, a
## night or a long rest under way.
func _world_may_change() -> bool:
	return holding or _pad_held or _finishing_step or hud.hold_button.button_pressed or _sleeping or not _night.is_empty() \
			or not _busy.is_empty() or _step != null or _run_to > world.time


## Every command the screen gives goes through here or `_apply`: the step under way first.
var _hud_due := false

func _apply(cmd: Dictionary) -> String:
	_finish_step()
	_hud_due = true
	return Commands.apply(world, defs, cmd)


func _command(cmd: Dictionary) -> bool:
	var err := _apply(cmd)
	if err != "":
		hud.toast(err, Palette.TEXT)
		return false
	dirty = true   # (0.79: saved at the next stop, pause or the safety net: the save policy)
	if map_view != null:
		map_view.refresh_flags()   # (a promise given or kept: its flag at once)
	return true


# --- screen --------------------------------------------------------------------------

func _build() -> void:
	for step in _build_steps():
		step.call()


## 0.40: the screen in steps, so the loading screen can draw between them (the order matters:
## each step uses what the ones before it made).
func _build_steps() -> Array:
	return [_build_map, _build_hud, _build_sheet, _build_menu, _build_screens, _build_help, _build_rest, _build_scripts]


## 0.47 (speed): the simulation's scripts that nothing here preloads, loaded while the boot
## screen shows (Lazy.WARM), not as a hitch the first time a villager's turn reaches one.
func _build_scripts() -> void:
	Lazy.warm()


var _terrain_plan := {}   # 0.55: TileArt.plan_coords from the loading thread, for the first map view

func _build_map() -> void:
	map_view = MapView.new()
	add_child(map_view)
	map_view.planned = _terrain_plan
	_terrain_plan = {}
	map_view.setup(world, defs)
	map_view.tapped.connect(_on_map_tapped)


func _build_hud() -> void:
	if DisplayServer.get_name() != "headless" and Sound._it == null:   # (1.0: the boot screen's, playing from the title, when there is one)
		add_child(Sound.new())  # 0.14: music, ambience, effects (none for the headless checks); before the menu reads its switches
	_ui = CanvasLayer.new()
	add_child(_ui)
	_insets = _safe_insets()
	var ui := _ui
	var insets := _insets
	hud = Hud.new()
	ui.add_child(hud)
	hud.build(insets)
	hud.hold_started.connect(_on_hold_started)
	hud.hold_ended.connect(_on_hold_ended)
	hud.pad_direction.connect(_on_pad)
	hud.pad_released.connect(_on_pad_released)
	minimap = Minimap.new()
	minimap.anchor_left = 0.5
	minimap.anchor_right = 0.5
	minimap.anchor_top = 0.5   # 0.79.3 (designer: "center the remaining sheet"): in the middle of the screen
	minimap.anchor_bottom = 0.5
	minimap.grow_horizontal = Control.GROW_DIRECTION_BOTH
	minimap.grow_vertical = Control.GROW_DIRECTION_BOTH
	ui.add_child(minimap)
	minimap.theme = UI.make()
	minimap.build(world, defs)
	hud.map_toggled.connect(func(): minimap.toggle())
	minimap.visibility_changed.connect(func(): hud.toasts_under_map(minimap.visible))   # 0.86: toasts and notifications behind the open map
	minimap.flag_wanted.connect(_open_new_flag)   # 0.67: a hold on the minimap: a flag there, with a note
	minimap.flag_tapped.connect(_open_flag)       # ...a tap on one: read it, or take it away
	minimap.site_tapped.connect(func(words: String): hud.toast(words, Palette.TEXT, 3.0))   # 0.72.1: a tap on a ruin found: its name and the searches left
	hud.sleep_pressed.connect(_open_rest)
	hud.do_pressed.connect(_open_do_menu)   # 0.65: Here the first time, then the tab last used
	hud.craft_pressed.connect(_open_craft)
	hud.people_pressed.connect(_open_people)
	hud.need_tapped.connect(_open_need)
	hud.eat_pressed.connect(func(): _satisfy("nutrition"))
	hud.drink_pressed.connect(func(): _satisfy("hydration"))
	var rows := []
	var listed: Array = defs.listed("needs").duplicate()
	listed.sort_custom(func(a, b):  # by tier, then as the data lists them
		var ta: int = defs.get_def("needs", a).tier
		var tb: int = defs.get_def("needs", b).tier
		return ta < tb or (ta == tb and defs.listed("needs").find(a) < defs.listed("needs").find(b)))
	for id in listed:
		if bool(defs.get_def("needs", id).get("on_hud", true)):   # 0.31+: safety and esteem live in the Mood sheet
			rows.append([id, defs.get_def("needs", id).label])
	rows.append(["_body", "Mood"])
	hud.setup_needs(rows)
	# 0.80 (the designer, 2026-12-06): no fight bar. The intents, methods, cards, Flee and Rouse are on
	# the Stance sheet (`_open_stance`); in a fight the top row has Stance and the formation you lead in.
	hud.formation_pressed.connect(_open_formation)
	_seen_events = world.events.size()
	_purged_seen = world.events_purged
	hud.zoom_pressed.connect(func():
		map_view.cycle_zoom()
		hud.show_zoom(map_view.next_zoom_in()))   # 0.91: + or - for the next tap
	# 0.72: Realm sits over Pack (it was in the menu's village card), and the bell beside the
	# status line opens the notifications seen lately
	hud.realm_pressed.connect(func():
		if not _sleeping and world.pc_entity().alive:
			_stop_time()
			_open_realm())
	hud.history_pressed.connect(func():
		_stop_time()
		if hud.in_fight_mode():   # 0.80: in a fight the bell is the log's history
			_open_fight_log()
		else:
			_open_history())
	hud.game_time = func() -> int: return world.time if world != null else 0
	hud.pack_pressed.connect(func():
		if not _sleeping and world.pc_entity().alive:
			_stop_time()
			_open_pack())
	hud.stance_pressed.connect(_open_stance)
	hud.menu_pressed.connect(_open_menu)
	hud.succeed_pressed.connect(_on_succeed)
	hud.new_character_pressed.connect(_confirm_new_character)


func _build_sheet() -> void:
	var ui := _ui
	var insets := _insets
	sheet = Sheet.new()
	sheet.opened.connect(_stop_placing)
	sheet.opened.connect(_hide_ground)   # 0.97: a burial ground's wash only while its marker's sheet is open (it sets it again)...
	sheet.closed.connect(_hide_ground)   # ...or a move of it is being placed
	sheet.opened.connect(func(): _save_wanted = _save_wanted or dirty)   # 0.79: a sheet opening saves (the save policy)
	ui.add_child(sheet)
	sheet.build(insets)
	sheet.top_bar = hud.top_panel if hud != null else null   # 0.42.1: sheets grow up to the top bar rather than scroll
	sheet.pad_top = hud.pad if hud != null else null   # 0.93: a card that comes up by itself keeps above the pad (Sheet.centre_card)
	if hud != null:
		hud.sheet = sheet   # 0.50.3: toasts sit above the sheet's top edge


func _build_menu() -> void:
	var ui := _ui
	var insets := _insets
	menu = MenuPanel.new()
	ui.add_child(menu)
	menu.build(insets, OS.is_debug_build())
	menu.hide()
	menu.closed.connect(func(): menu.hide())
	menu.export_pressed.connect(_export)
	menu.import_pressed.connect(_import)
	menu.new_character_pressed.connect(_confirm_new_character)
	menu.try_pressed.connect(_confirm_try)   # 0.98 (npe_switch)
	menu.back_pressed.connect(_confirm_back)
	menu.leave_home_pressed.connect(func():   # 0.79
		menu.hide()
		_ask_leave_home())
	arena = ArenaView.new(self)
	menu.arena_pressed.connect(func():   # 0.66
		menu.hide()
		arena.open_setup())


func _build_screens() -> void:
	var ui := _ui
	var insets := _insets
	crossing_screen = CrossingScreen.new()   # 0.79
	ui.add_child(crossing_screen)
	crossing_screen.build(insets)
	minigames = Minigames.new()
	ui.add_child(minigames)
	minigames.build(insets)
	minigames.round_done.connect(_on_practice_round)
	minigames.closed.connect(func(): _refresh_hud())
	hud.covers.append(minigames)   # 0.69.1: no toast over a lesson's game (it waits for the game to close)
	hud.practise_pressed.connect(_open_practice)
	hud.order_pressed.connect(_give_order)   # 0.79: band orders from the quick row
	hud.band_pressed.connect(_open_band_status)   # 0.91: the band status button under Menu
	hud.order_held.connect(func(o): hud.toast(String(ORDER_TOAST.get(o, "")), Palette.TEXT, 7.0))
	hud.date_tapped.connect(_open_year)
	hud.statuses_tapped.connect(_open_health)   # 0.99.1: the status row
	almanac = AlmanacScreen.new()
	ui.add_child(almanac)
	almanac.build(insets, defs)
	season_card = SeasonCard.new()
	ui.add_child(season_card)
	season_card.build(insets)
	almanac.closed.connect(func(): almanac.hide())
	menu.almanac_pressed.connect(func(): _open_almanac())
	menu.news_pressed.connect(func(): _open_news("news"))


func _build_help() -> void:
	var ui := _ui
	var insets := _insets
	help_screen = HelpScreen.new()
	ui.add_child(help_screen)
	help_screen.build(insets, defs)
	help_screen.closed.connect(func(): help_screen.hide())
	menu.help_pressed.connect(func():
		help_screen.open())
	map_view.inspected.connect(_open_inspect)


func _build_rest() -> void:
	var ui := _ui
	var insets := _insets
	credits_screen = CreditsScreen.new()
	ui.add_child(credits_screen)
	credits_screen.build(insets)
	credits_screen.closed.connect(func(): credits_screen.hide())
	menu.perf_log_toggled.connect(set_perf_log)   # 0.79
	menu.speed_test_toggled.connect(apply_speed_tests)   # 0.79.2
	menu.credits_pressed.connect(func():
		credits_screen.open())
	changes_screen = ChangesScreen.new()
	ui.add_child(changes_screen)
	changes_screen.build(insets)
	changes_screen.closed.connect(func(): changes_screen.hide())
	menu.changes_pressed.connect(func(): changes_screen.open())
	if DisplayServer.get_name() != "headless" and not "--no-title" in OS.get_cmdline_user_args() and not (boot != null and boot.shows_title()):
		title = TitleScreen.new()  # the headless checks drive the game directly: no title for them
		ui.add_child(title)   # (0.49: unless the loading screen has it up already, the game loading behind it)
	menu.obituaries_pressed.connect(func(): HistoryScreens.obituaries(sheet, world, defs))
	menu.fights_pressed.connect(func(): HistoryScreens.fights(sheet, world, defs))   # 0.43
	menu.faith_pressed.connect(_open_faith)   # 0.97
	menu.story_pressed.connect(func(): _open_story(world.pc))
	menu.history_pressed.connect(func(): HistoryScreens.homestead(sheet, world, defs))
	menu.lead_pressed.connect(_open_lead)  # slice 6
	# 0.69: offers are answered from Talk, not the menu; 0.72: Realm is the map screen's (hud.realm_pressed);
	# 0.72.1: petitions too are answered from Talk (`_petition_row`)
	menu.skills_pressed.connect(func():
		_open_skills())
	menu.character_pressed.connect(func():
		_open_character())
	ui.move_child(sheet, -1)  # the history screens open over the menu
	# 0.42.1 (playtest: "If I click 'close' from some main menu items, some go to the map, some go
	# back to the main menu. They should all go back to the main menu"): nothing opened from the
	# menu hides it any more; each opens over it, so closing lands back on it.

	var top := CanvasLayer.new()
	top.layer = 10
	add_child(top)
	_fade = ColorRect.new()
	_fade.color = Color(0.02, 0.02, 0.05, 0.0)
	_fade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_fade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top.add_child(_fade)
	_night_pic = NightPicture.new()
	_night_pic.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_night_pic.mouse_filter = Control.MOUSE_FILTER_STOP   # nothing underneath takes a tap while the night passes
	_night_pic.modulate.a = 0.0
	_night_pic.visible = false
	top.add_child(_night_pic)
	if not world.pc_entity().alive:
		_show_death()
	_refresh_hud()


## 0.31+ (playtest: "make sure there's an indicator so I know if I need to recast"): a keep
## spell running out on the pack, or on a store it was cast over, is said once.
var _kept_seen := {}   # "pack" or store id -> the keep_until last seen running
func _keep_watch() -> void:
	var pc := world.pc_entity()
	var now := {}
	if int(pc.keep_until) > world.time:
		now["pack"] = int(pc.keep_until)
	for s in world.structures:
		if int(s.get("keep_until", 0)) > world.time:
			now[s.id] = int(s.keep_until)
	for k in _kept_seen:
		if str(k) != "pack" and not _mine_structure(int(k)):
			continue   # 0.50.3 (playtest: "maud's keep spell wearing off"): only the player's pack and stores of theirs
		if not now.has(k) and world.time >= int(_kept_seen[k]) and world.time - int(_kept_seen[k]) < 3600:
			hud.toast(("The keep spell on your pack has worn off: food in it spoils again." if str(k) == "pack" else "The keep spell on the store has worn off: cast it again standing there."), Palette.TEXT, 6.0)
	_kept_seen = now


## 0.35 (playtest: "Home again" at the end of winter though he'd been home all day, and when
## he slept): the card followed left/entered events, and a missed "entered" left a stale
## `away_since` for the next arrival to find. Now it is where the character is: outside the
## home's area starts the clock, back inside after away_card_hours shows the card.
func _away_watch() -> void:
	var pc := world.pc_entity()
	if pc.pos == null or not pc.alive:
		return
	var home := _home_reach(pc)
	if home.size == Vector2i.ZERO:
		if pc.ai.has("away_since"):
			_hold_world()
		pc.ai.erase("away_since")
		return
	var inside := home.has_point(pc.pos)
	if not inside:
		if not pc.ai.has("away_since"):
			_hold_world()
			pc.ai["away_since"] = world.time
		return
	if pc.ai.has("away_since"):
		_hold_world()
		var since: int = int(pc.ai.away_since)
		pc.ai.erase("away_since")
		if world.time - since >= int(defs.config.tiers.away_card_hours * Clock.HOUR):
			_show_away_card.call_deferred(since)


## 0.35 (playtest: "as buildings are added to the homestead, the area that counts as leaving
## and coming back should also get bigger"): home, for the card, is the home's area grown to
## take in everything built within REACH_LOOK tiles of it that stands in no other place
## (fields, pens, a forge, new huts), then REACH_MARGIN more all round; 0.85: and out to its
## border (Culture), so you are home at the line. Only the card uses it: the settlement area the
## sim uses (safety, errands) is unchanged.
const REACH_LOOK := 30
const REACH_MARGIN := 4
var _reach := Rect2i()
var _reach_key := ""

func _home_reach(pc) -> Rect2i:
	var home := Places.home_area(world, pc)
	if home.size == Vector2i.ZERO:
		return home
	# 0.85 (playtest: "Good to be home again should trigger at the influence border"): home reaches
	# out to its border (Culture), the lines drawn on the map, as well as its buildings
	var bd: Rect2i = Culture.shown_border(world, Places.home_id(world, pc))   # (0.96: as drawn, pushed back by a neighbour's)
	var key := "%s|%d|%d|%s" % [home, world.structures.size(), world.plans.size(), bd]
	if key == _reach_key:
		return _reach
	var look := home.grow(REACH_LOOK)
	var r := home
	for st in world.structures:
		var at := Vector2i(int(st.pos[0]), int(st.pos[1]))
		var sd: Dictionary = defs.get_def("structures", st.type)
		if not look.has_point(at) or sd.has("finds") or sd.get("loose", false) or sd.get("makeshift", false) or sd.has("grows") or sd.has("raft"):
			continue   # a ruin, a dropped pile, a band's camp: not the homestead (0.54: nor a young tree or bush; 0.62: nor a tent or a raft; 1.1: nor any makeshift camp thing)
		var place: Dictionary = world.map.place_at(at)
		if not place.is_empty() and not Places.area(world, String(place.id)).intersects(home):
			continue   # another village's
		var fp: Array = defs.get_def("structures", st.type).get("footprint", [1, 1])
		r = r.merge(Rect2i(at, Vector2i(int(fp[0]), int(fp[1]))))
	_reach = r.grow(REACH_MARGIN)
	if bd.size != Vector2i.ZERO:
		_reach = _reach.merge(bd)
	_reach_key = key
	return _reach


func _refresh_hud() -> void:
	var _ht := Prof.t()
	_keep_watch()
	_ht = Prof.lap("hud keep", _ht)
	_away_watch()
	_ht = Prof.lap("hud away", _ht)
	_pet_call_watch()
	_sally_invite_watch()   # 0.98
	_spotted_watch()
	_ht = Prof.lap("hud pets", _ht)
	_found_card().watch()   # 0.83: a village where you sleep? (view/found_card.gd)
	_birth_card().watch()   # 0.84: a child of yours born: name them (view/birth_card.gd)
	if dream_ui != null:
		dream_ui.watch()   # 0.84 (dream): the tutorial's step on the banner; its end
	_sight_marks()
	_ht = Prof.lap("hud sight", _ht)
	hud.mark_talk(world.pc_entity().ai.has("petition"))   # 0.72.1: a petition waits at the top of Talk
	hud.show_zoom(map_view.next_zoom_in())   # 0.91: Zoom's + or - (a fight's zoom-out moves it too; a compare when nothing changed)
	var cal: Dictionary = defs.config.calendar
	var t := world.time
	hud.show_clock("%s, day %d · Year %d" % [Clock.season(t, cal).capitalize(), Clock.day_of_season(t, cal), Clock.year(t, cal)],
			"%02d:%02d" % [Clock.hour(t), Clock.minute(t)], weather_line())
	_ht = Prof.lap("hud clock", _ht)
	var pc := world.pc_entity()
	hud.show_statuses(statuses(pc) if pc != null and pc.alive else [])   # 0.99.1
	for id in defs.ids("needs"):
		var d: Dictionary = defs.get_def("needs", id)
		if not bool(d.get("on_hud", true)):
			continue
		var s := Needs.stage_of(defs, pc, id)
		hud.show_need(id, d.label, pc.needs[id], s.get("label", "Fine") if not s.is_empty() else "Fine", _severity(d, s), _trend(id, float(pc.needs[id])))
	_ht = Prof.lap("hud needs", _ht)
	# Combat (slice 3): the bar shows while there's a fight on or a hostile near; the last
	# chip turns into HP and Strength while hurt or fighting.
	var hostiles: Array = Combat.hostiles_near(world, defs, pc) if pc.alive else []
	var fighting: bool = pc.alive and Combat.in_combat(world, pc)
	# 0.62.1: their side fighting within sight (Combat.side_fight): the toggle says Fight, the
	# strip shows (not on Flee: the pad stays, to run), a toast tells it once
	var side: Array = Combat.side_fight(world, pc) if pc.alive and not _sleeping else []
	var side_near: bool = not fighting and not side.is_empty()
	if pc.alive and not _sleeping:
		_fight_toast(pc, fighting, side)
	_fight_zoom(pc, fighting, hostiles, side)   # 0.83.2
	# Sound (0.14): what the music is for, and the air around the character.
	var daylight: float = Clock.daylight(world.time, defs.config.calendar)
	if is_instance_valid(title) or new_world != null:   # 0.51: the new-world flow is the title's
		Sound.mood("title")
	elif credits_screen != null and credits_screen.visible:
		Sound.mood("credits")
	elif not pc.alive:
		Sound.mood("quiet")
	else:
		# 0.86 (playtest: the music cut off as a hunt began and again as it ended): a fight neither
		# stops nor switches the music; it plays on by the time of day (the danger pool is unused)
		Sound.mood("day" if daylight > 0.3 else "night")
	Sound.air(daylight, pc.pos != null and world.warmth_at(pc.pos) > 0.0)
	if pc.pos != _last_step_pos:
		if _last_step_pos != null and pc.alive and steps_heard(pc):
			Sound.sfx("step_%d" % (1 + (pc.pos.x * 7 + pc.pos.y * 3) % 3), 0.0, 0.08)
		_last_step_pos = pc.pos
	hud.set_fight_mode((fighting or (side_near and String(pc.stance.get("intent", "")) != "flee")) and not _sleeping)   # 0.57: a fight's screen is the fight (a hostile only near keeps the pad, to walk away)
	if hud.in_fight_mode():   # 0.80: what casting is costing (Cards.cast_warning), over the log
		var fw: Array = FightLog.warning_words(defs, Cards.cast_warning(world, defs, pc))
		hud.show_fight_warn(String(fw[0]), int(fw[1]))
	map_view.hush = hud.in_fight_mode()   # 0.80: in a fight only the big moments float (`_float_event`)
	if hud.in_fight_mode() and Engine.get_process_frames() % 15 == 0:   # 0.67: the formation you lead in (0.80: on the fight's top row)
		hud.show_formation(defs, _my_formation(pc))
	# 0.69.1 (playtest: "keep the character centred always... the HUD bars never hide the character"):
	# the character in the middle of the map that shows, between the top bar and the first thing of
	# the bottom block (the combat bar too, when it is up: it takes map, not the character's surroundings)
	var band: Vector2 = hud.map_band()
	map_view.view_shift = hud.get_viewport_rect().size.y * 0.5 - (band.x + band.y) * 0.5
	if hud.in_fight_mode() and pc.hp <= 0:   # 0.80 (0.62's strip, folded in): at HP 0 the blows take Strength, and at 0 Strength you die
		var strength := int(pc.attributes.get("strength", STR_MAX))
		hud.show_need("_body", "STR %d/%d" % [strength, maxi(1, strength + int(pc.wounds))], 100.0 * strength / maxi(1, strength + int(pc.wounds)), "HP 0", 3)
	elif fighting or side_near or not hostiles.is_empty() or _hurt_now(pc):   # 0.62: HP on the last chip with a hostile near too (0.91.1: a lasting injury alone leaves it Mood)
		var sick: String = "" if pc.conditions.is_empty() else Disease.stage_def(defs, pc.conditions[0]).label.capitalize()
		# 0.80 (designer: I'm "coughin"): with a sickness beside it the chip says "HP 18", not "HP 18/20", so the word fits
		hud.show_need("_body", ("HP %d" % pc.hp) if sick != "" else ("HP %d/%d" % [pc.hp, pc.hp_max]), 100.0 * pc.hp / maxi(1, pc.hp_max), sick if sick != "" else "STR %d" % int(pc.attributes.get("strength", STR_MAX)), maxi(_hp_severity(pc), 2 if (sick != "" and Disease.capacity_mult(defs, pc) <= 0.5) else 0))
	elif pc.health < 100.0:
		var hs := 3 if pc.health < 40.0 else (2 if pc.health < 75.0 else 1)
		hud.show_need("_body", "Health", pc.health, "%d" % roundi(pc.health), hs)
	else:
		var m := Needs.mood(defs, pc)
		hud.show_need("_body", "Mood", m, _mood_word(m), 0 if m >= 50 else (1 if m >= 35 else (2 if m >= 20 else 3)))
	_ht = Prof.lap("hud combat", _ht)
	var walking: bool = pc.action != null and pc.action.type == "walk"
	var status: String
	var worst := Needs.worst(defs, pc)
	var serious: bool = not worst.is_empty() and _severity(defs.get_def("needs", worst[0]), worst[1]) >= 2 \
			and _stage_bites(worst[1])   # 0.46 (playtest: "'Garrick is isolated' ... never goes away, can't see crafting notes"): only a stage that does more than sour the mood comes before the work's line
	var need_line: String = "" if worst.is_empty() else "%s is %s. %s" % [pc.name, String(worst[1].get("label", worst[1].id)).to_lower(), _hint(worst[0])]
	if not pc.alive:
		status = "%s is dead." % pc.name
	elif pc.in_break:
		status = "%s has broken down (%s) and isn't listening. Tap Wait to let it pass." % [pc.name, pc.break_state.get("why", "")]
	elif fighting:
		# 0.65 (phase 2; playtest, 0.57: "Change the UI during fights... leave just the stance picker
		# and Flee"): who, and nothing the screen already shows (the stance is lit on the picker, HP
		# and the needs the spells draw on are in the strip by Menu)
		status = "Fighting %s.%s" % [_foe_words(pc, hostiles), "" if holding else " Tap Fight."]
	elif side_near and pc.action == null:   # 0.62.1: their side's fight in sight, the player not in it yet
		var pair := _side_pair(pc, side)
		status = "%s.%s" % [("%s is fighting %s" % [pair[0].name, EventText.who_words(world, pair[1].id)]) if not pair.is_empty() else "A fight near",
				" Tap Fight to join." if String(pc.stance.get("intent", "")) != "flee" else " Keep away, or tap Fight to run from it."]
	elif not hostiles.is_empty():
		status = "%s is near. Tap Stance to choose how to meet it, or keep away." % _cap(EventText.who_words(world, hostiles[0].id))
	elif pc.action != null and pc.action.type == "chat":
		status = "Talking with %s.%s" % [world.entities[int(pc.action.with)].name, "" if holding else " Tap Talk to pass the time."]
	elif pc.action != null and pc.action.type == Chest.FORCE:  # 0.99: breaking a chest open
		status = "Breaking the chest open: %s left.%s" % [_duration(maxi(0, int(pc.action.until) - world.time) / 60), "" if holding else " Tap Work to carry on."]
	elif pc.action != null and pc.action.type == "study" and pc.ai.has("study"):  # 0.35: a building's plan by looking
		var sx: Dictionary = pc.ai.study
		status = "Studying the %s: %s left.%s" % [String(defs.get_def("structures", String(sx.plan)).label).to_lower(),
				_duration(maxi(0, int(sx.until) - world.time) / 60), "" if holding else " Tap Work to carry on."]
	elif pc.action != null and pc.action.type == "write" and pc.ai.has("write"):  # 0.68: a plan in ink
		var wx: Dictionary = pc.ai.write
		status = ("Writing a scroll of %s: %s left.%s" if Calligraphy.kind_of(String(wx.plan)) == Calligraphy.SPELL else "Writing a plan of a %s: %s left.%s") % [Calligraphy.thing_words(defs, String(wx.plan)), _duration(maxi(0, int(wx.until) - world.time) / 60), "" if holding else " Tap Work to carry on."]
	elif pc.action != null and pc.action.type == "pitch":  # 0.62: a tent going up or coming down
		status = "%s the tent: %s left.%s" % ["Striking" if pc.action.has("strike") else "Pitching",
				_duration(maxi(0, int(pc.action.until) - world.time) / 60), "" if holding else " Tap Work to carry on."]
	elif pc.action != null and pc.action.type == "unmake":  # 0.46: taking a thing apart
		var pk := String(pc.action.get("plan", ""))   # (0.72: a plan or scroll, by what it is of)
		status = "Taking %s apart: %s left.%s" % [(("a scroll of " if Calligraphy.kind_of(pk) == Calligraphy.SPELL else "a plan of the ") + Calligraphy.thing_words(defs, pk)) if pk != "" else EventText._a_thing(defs, String(pc.action.item)),
				_duration(maxi(0, int(pc.action.until) - world.time) / 60), "" if holding else " Tap Work to carry on."]
	elif pc.action != null and pc.action.type == "experiment" and pc.ai.has("experiment"):  # magic2
		var x: Dictionary = pc.ai.experiment
		var sd: Dictionary = defs.get_def("spells", String(x.spell))
		var what: String = ("magic; your thoughts keep turning to %s" % String(defs.get_def("needs", String(sd.cast_cost.need)).label).to_lower()) \
				if x.has("open") else String(sd.label).to_lower()
		status = "Working out %s: %s left, %d%% it works.%s" % [what,
				_duration(maxi(0, int(x.until) - world.time) / 60), int(x.pct), "" if holding else " Tap Work to carry on."]
	elif pc.action != null and pc.action.type == "tutor":   # 0.82: the player teaching (systems/tutor.gd)
		var tc: Dictionary = pc.action.get("c", {})
		var st = world.entities.get(int(pc.action.get("student", -1)))
		status = "Teaching %s %s: %s left.%s" % [st.name if st != null else "them", Tutor.what_words(defs, String(pc.action.get("key", ""))),
				_duration(maxi(1, int(tc.get("left", 0))) / 60), "" if holding else " Tap Wait to carry on."]
	elif pc.action != null and pc.action.type == "channel":   # 0.58: a spell worked standing still (Tend the land)
		status = "%s: %s left.%s" % [String(defs.get_def("spells", String(pc.action.get("spell", ""))).get("label", "Casting")),
				_duration(maxi(1, int(pc.action.until) - world.time) / 60), "" if holding else " Tap Work to carry on."]
	elif walking and pc.action.has("lay"):   # 0.53: laying a path as they walk (systems/paths.gd)
		status = "%s %s: %s left.%s%s" % ["Clearing the way for" if pc.action.has("clear") else "Laying", EventText._a_path(defs, String(pc.ai.get("pave", ""))), _duration(maxi(1, int(pc.action.get("lay_left", 0)) / 60)), _cart_status(pc),
				"" if holding else " Tap Build to carry on."]   # 0.57: felling and grubbing first (0.74: left owing when time stopped: the toggle carries it on)
	elif walking and pc.action.has("thorn"):   # 1.1 (thornwall): a tree sung into a thornwall as they walk (systems/oaksong.gd)
		status = "Singing a thornwall: %s left.%s%s" % [_duration(maxi(1, int(pc.action.get("thorn_left", 0)) / 60)), _cart_status(pc), "" if holding else " Tap Build to carry on."]
	elif walking and pc.action.has("sail"):   # 0.77: a longship on a heading
		status = "Sailing %s.%s" % [Rafts.heading_words(int(pc.action.sail[0]), int(pc.action.sail[1])), "" if holding else " Tap Wait to sail on."]
	elif walking and pc.action.has("dir"):
		# "Can't go that way" only while pushing at something: between two steps the path is
		# briefly empty too, and the line used to flicker (0.15).
		status = String(pc.action.get("why", "Can't go that way.")) if pc.action.get("blocked", false) else "Walking %s%s.%s" % [_compass(Vector2i(pc.action.dir[0], pc.action.dir[1])),
				(", laying %s" % EventText._a_path(defs, String(pc.ai.pave))) if pc.ai.has("pave") else ((", planning %s" % EventText._a_path(defs, String(pc.ai.plan_pave))) if pc.ai.has("plan_pave") else (", singing a thornwall" if pc.ai.has(Oaksong.WALKING) else "")), _cart_status(pc)]
	elif walking:
		var mins: int = Movement.seconds_left(world, defs, pc) / 60
		status = "%s: %d tiles to go, about %s.%s" % ["Walking" if holding else "Route set", pc.action.path.size(), _duration(mins), _cart_status(pc)]
	elif pc.action != null and pc.action.type == "work":
		var pd: Dictionary = defs.get_def("processes", pc.action.process)
		var left: int = (_work_need(pc) - int(pc.action.progress)) / 60
		var done: int = _run_done(pc)   # 0.87: what the run has made (items), not its rounds
		var more := _rounds_left(pc, pc.action.process, true) if pc.action.repeat else -1  # 0.16 (playtest): "1 done, 6 remaining"
		var tally := ""
		if more >= 0:
			tally = " · %d done, %d remaining" % [done, more]
		elif done > 0:
			tally = " · %d done" % done
		status = "%s: %s left%s.%s" % [pd.label, _duration(left), tally, "" if holding else " Tap Work to carry on."]
	elif pc.action != null and pc.action.type == "lay_path":   # 0.53
		var lleft: int = (Paths.job_seconds(defs, pc, pc.action) - int(pc.action.progress)) / 60   # 0.74: the clearing and the laying
		status = "%s %s here: %s left.%s" % ["Clearing the way for" if pc.action.has("clear") else ("Singing the trees aside for" if pc.action.has("sung") and int(pc.action.progress) < int(pc.action.get("clear_s", 0)) else "Laying"), EventText._a_path(defs, String(pc.action.path)), _duration(maxi(1, lleft)), "" if holding else " Tap Build to carry on."]
	elif pc.action != null and pc.action.type == "build":
		var pl = Building.get_plan(world, int(pc.action.plan))
		if pl != null:
			status = "Building the %s: %s of work left.%s" % [defs.get_def("structures", pl.type).label.to_lower(), _duration(int(Building.hours_left(defs, pl) * 60)), "" if holding else " Tap Build to carry on."]
	elif serious or not worst.is_empty():
		status = need_line
	elif pc.ai.has("offer"):
		status = Offers.words(world, defs, pc.ai.offer) + " Tap Talk to answer."   # 0.69.1: answered from Talk, not the menu
	elif pc.ai.has("sally") and not holding:   # 0.66
		if String(pc.ai.sally.get("k", "")) == "trip":   # 0.67: your band's trip (sim/systems/trip.gd)
			status = "%s, %s. Do → Here → Go home ends the trip." % [_trip_words(String(pc.ai.sally.get("tk", "")), String(pc.ai.sally.get("nm", ""))), _company_words(int(pc.ai.sally.get("f", []).size()))]
		else:
			status = "Out against the band, %s. Attack and they fight with you; Do → Here → Go home ends it." % _company_words(int(pc.ai.sally.get("f", []).size()))
		if Orders.word(pc) != "follow":   # 0.79: the order the band is under
			status = "%s · %s" % [String(ORDER_NAMES.get(Orders.word(pc), "")), status]
	elif pc.ai.has("follow") and not holding:   # 0.98: out with a housemate's sally
		var ldr = world.entities.get(int(pc.ai.follow.get("l", -1)))
		status = "Out with %s against the band. You keep at their side; Wait lets it play out." % (ldr.name if ldr != null else "them")
	elif not Pets.pending(world, defs, false).is_empty():   # 0.72: a starving pet calling on you (the sheet was put by)
		var pet = world.entities.get(int(Pets.pending(world, defs, false).animal))
		status = "%s %s Tap them to feed them." % [Pets.call_words(defs, pet), Pets.hint_words(defs, pet)]
	elif pc.ai.has("petition"):   # 0.39
		status = "%s waits on your answer (%s left). Tap Talk to answer." % [String(pc.ai.petition.get("nm", "Someone")), Petitions.left_words(world, pc.ai.petition)]
	elif holding:
		status = "Waiting. Time passes."
	elif pc.ai.has("carrying"):   # 0.45
		status = "Carrying the %s (walking slower). Do → Set it down, where it should stand." % String(defs.get_def("structures", String(pc.ai.carrying.type)).get("label", "thing")).to_lower()
	else:
		status = "Hold the pad to walk; tap Wait to let time pass." if ROUTE_BY_TAP == false else "Tap the map to choose where to go."
	_ht = Prof.lap("hud status", _ht)
	var aura := Magic.aura_of(pc)
	if aura != "":   # 0.64: an aura held shows for as long as it is (Do → Cast lets it go)
		status = ("%s · %s" if fighting else "Holding %s · %s") % [String(defs.get_def("spells", aura).label), status]
	var teacher = _teacher_of(pc)
	# 0.25: standing by at a lesson with a game to it: offer a round (it makes the lesson go faster).
	var can_practise: bool = teacher != null and pc.action == null and not fighting and Minigames.has_game(String(teacher.action.skill)) \
			and (teacher.pos - pc.pos).length() <= 1.5
	hud.practise_button.visible = can_practise
	_orders_watch(pc)   # 0.79
	if can_practise:
		hud.practise_button.text = "Practise: %s" % Minigames.game_name(String(teacher.action.skill)).to_lower()
	if teacher != null and not walking and (pc.action == null or pc.action.type == "work"):
		var sk: String = teacher.action.skill
		var sd: Dictionary = defs.get_def("skills", sk)
		var gated: bool = sd.get("taught_gated", false) and not pc.skills.has(sk)
		# 0.27 (playtest: "harvesting and being taught medicine at the same time feels wrong"): the
		# lesson only counts while you stand by or work at that very skill. At other work it
		# waits, and the line says so (it used to read as if both were going on).
		var at_it := ""
		if pc.action != null and pc.action.type == "work":
			at_it = String(defs.get_def("processes", pc.action.process).get("skill", ""))
		if pc.action == null:
			status = "%s is teaching you %s (stand by, or practise it with them beside you).%s" % [teacher.name, sd.label.to_lower(), "" if holding else " Tap Learn."]
		elif at_it == sk:
			status = "%s · learning %s from %s as you work: the lesson counts half as much again." % [status.trim_suffix("."), sd.label.to_lower(), teacher.name]
		else:
			status = "%s · %s's lesson in %s waits: this isn't %s." % [status.trim_suffix("."), teacher.name, sd.label.to_lower(), sd.label.to_lower()]
	var act: String = "wait" if pc.action == null or pc.action.type == "sleep" else "build" if _laying_tile(pc) else {"walk": "walk", "work": "work", "build": "build", "chat": "talk", "tutor": "talk", "experiment": "work", "study": "work", "write": "work", "unmake": "work", "lay_path": "build", "channel": "work", "pitch": "work", "force_chest": "work"}.get(pc.action.type, "wait")
	if teacher != null and act == "wait":
		act = "learn"
	if fighting or (side_near and pc.action == null):
		act = "fight"
	var names := {"wait": "Wait", "walk": "Walk", "work": "Work", "build": "Build", "talk": "Talk", "learn": "Learn", "fight": "Fight"}
	if act in ["work", "build"]:   # 0.96: the button says the very work, going or left to carry on
		var hv := hold_verb(pc)
		if hv != "":
			names[act] = hv
	if not holding and names[act] != "Work" and names[act] != "Wait":   # 1.2 (wait_button_next): the line's "Tap Work" names the button as it reads ("Tap Dig to carry on")
		status = status.replace(" Tap Work to ", " Tap %s to " % names[act]).replace(" Tap Wait to carry on", " Tap %s to carry on" % names[act])
	# 0.50.3 (playtest: "'Wren is exhausted' overlays the foraging I'm doing so I can't see what I'm
	# doing"): a need that bites used to take the status line from the work; now it has a line
	# of its own above it, and the work's line and its bar stay.
	var warn: String = need_line if serious and pc.alive and not pc.in_break and status != need_line else ""
	# 0.62: what the line is about, so its rows hold for the whole task (hud._size_status)
	var task: String = "" if pc.action == null or fighting else "%s|%s|%s" % [pc.action.type, pc.action.get("process", ""), pc.action.get("plan", "")]
	_ht = Prof.lap("hud teach", _ht)
	# 0.80 (the designer: "Fight/Pause, at the very bottom"): a fight's toggle says what a tap does,
	# Fight while it waits and Pause while it runs
	# 0.99 (wait_button_words; the designer: "the off toggle should just be Pause (instead of Stop
	# Waiting, Stop Fighting, etc)"): running, it says Pause, whatever runs; stopped, what a tap would
	# do (Wait, Fight, Build, or the work's own word). The status line above says what is under way.
	hud.show_status(status, "Pause" if hud.hold_button.button_pressed else names[act], _progress_of(pc, teacher),
			warn, _severity(defs.get_def("needs", worst[0]), worst[1]) if warn != "" else 2, task)
	hud.show_hold_icon("pause" if hud.hold_button.button_pressed else hold_icon_key(pc, act), defs)   # 1.2 (wait_button_next)
	Prof.lap("hud show_status", _ht)


## 0.57: the length of the round under way as the sim reckons it (Work.tick's `need`, the length
## last worked out, which its progress is a share of), else as it would be worked out now.
func _work_need(pc) -> int:
	return int(pc.action.get("need", Work.labour_seconds(defs, pc, pc.action.process, world)))


## How far along what the character is doing is, 0..1, or -1 for nothing to show.
func _progress_of(pc, teacher) -> float:
	var a = pc.action
	if a != null:
		match a.type:
			"work":
				return float(a.progress) / maxf(1.0, float(_work_need(pc)))
			"build":
				var pl = Building.get_plan(world, int(a.plan))
				if pl != null:
					return 1.0 - Building.hours_left(defs, pl) / maxf(0.01, Building.labour_of(defs, pl))   # 0.46: an upgrade's own hours
			"chat":
				var since: int = int(a.get("since", a.until))
				return float(world.time - since) / maxf(1.0, float(int(a.until) - since))
			"experiment":  # magic2
				return Magic.experiment_progress(world, pc)
			"channel":  # 0.58
				return Magic.channel_progress(world, pc)
			"tutor":  # 0.82
				var tc: Dictionary = a.get("c", {})
				var whole := float(int(tc.get("until", world.time)) - int(a.get("since", world.time)))
				return clampf(float(world.time - int(a.get("since", world.time))) / maxf(1.0, whole), 0.0, 1.0)
			"study":  # 0.35
				return load("res://sim/systems/plans.gd").study_progress(world, pc)
			"force_chest":  # 0.99
				return Chest.force_progress(world, pc)
			"write":  # 0.68
				return Calligraphy.progress(world, pc)
			"unmake":  # 0.46
				return Unmake.progress(world, pc)
			"pitch":  # 0.62
				return Tents.progress(world, pc)
			"lay_path":  # 0.53
				return float(a.progress) / maxf(1.0, Paths.job_seconds(defs, pc, a))   # 0.74: a clearing first spans the one bar
			"walk":   # 0.53: a tile being laid as they walk
				if a.has("lay") and pc.ai.has("pave"):
					var whole: float = maxf(1.0, float(a.get("lay_whole", Paths.labour_seconds(defs, pc, String(pc.ai.pave)))))   # 0.57: a clearing and the laying together
					return clampf(1.0 - float(a.lay_left) / whole, 0.0, 1.0)
				if a.has("thorn"):   # 1.1: a tree being sung into a thornwall as they walk
					return clampf(1.0 - float(a.thorn_left) / maxf(1.0, float(Work.labour_seconds(defs, pc, Oaksong.WALL, world))), 0.0, 1.0)
	if teacher != null:
		var dream_share: float = Dreaming.lesson_share(world)
		if dream_share >= 0.0:   # 0.99.1: the dream's lesson is four games (or two hours): the bar says so
			return dream_share
		var sk: String = teacher.action.skill
		var sd: Dictionary = defs.get_def("skills", sk)
		if sd.get("taught_gated", false) and not pc.skills.has(sk):
			return pc.learning.get(sk, 0.0) / float(sd.teaching_hours_to_unlock)
		var c: Dictionary = teacher.ai.get("commit", {})
		var since: int = int(c.get("since", c.get("until", world.time)))
		return float(world.time - since) / maxf(1.0, float(int(c.get("until", world.time)) - since))
	return -1.0


## Whoever is teaching the character right now, or null.
func _teacher_of(pc):
	for e in world.living_people():   # 0.79 (speed: every HUD refresh): the living, in id order (World.living_people)
		if e.kind == "person" and e.alive and e.action != null and e.action.type == "teach" and int(e.action.student) == pc.id:
			return e
	return null


static func _compass(d: Vector2i) -> String:
	var ns := "north" if d.y < 0 else ("south" if d.y > 0 else "")
	var ew := "east" if d.x > 0 else ("west" if d.x < 0 else "")
	return ns + ew


## 0 = met; then 1..3 by how far down the need's stages it is (the last stage is 3).
static func _severity(d: Dictionary, s: Dictionary) -> int:
	if s.is_empty():
		return 0
	var i: int = d.stages.find(s)
	return 3 if i == d.stages.size() - 1 else mini(i + 1, 2)


static func _mood_word(m: float) -> String:
	if m >= 75:
		return "Thriving"   # 0.88: needs well met lift mood past content (Needs.well_of); learning comes easier
	if m >= 60:
		return "Content"   # 0.88: 60, the base, is content (was 65)
	if m >= 50:
		return "Steady"
	if m >= 35:
		return "Uneasy"
	if m >= 20:
		return "Low"
	return "Miserable"


## What helps with a need, from how it works rather than which need it is.

## A need's stage that does more than sour the mood: slows you, harms you, or drops you.
static func _stage_bites(stage: Dictionary) -> bool:
	for k in stage.get("effects", {}):
		if String(k) != "mood":
			return true
	return false

func _hint(id: String) -> String:
	var d: Dictionary = defs.get_def("needs", id)
	match d.change.driver:
		"awake":
			return _sleep_hint()
		"exposure":
			return "Get warm: the hut, or near the fire."
		"from_bonds":
			return "Company and belonging help."
	match d.get("satisfied_by", ""):
		"nutrition":
			return _eat_hint()
		"hydration":
			return _drink_hint()
	return ""


## 0.62.1 (playtest: "Sleep, best in the hut" beside Willowham's empty hut, its door shut to you):
## where you could sleep, as the doors stand to you (Doors.door): your own roof, else the nearest
## open one within SLEEP_HINT_REACH, else where you can, or ask to stay the night. Asked every
## frame by the status line: kept for the tile and the game hour.
const SLEEP_HINT_REACH := 30
var _sleep_memo := ["", null]

func _sleep_hint() -> String:
	var pc := world.pc_entity()
	if pc.pos == null:
		return "Sleep."
	var key := [pc.pos, world.time / Clock.HOUR, world.structures.size()]
	if _sleep_memo[1] == key:
		return _sleep_memo[0]
	var mine = null
	var open = null
	var shut := false
	var mine_d := INF
	var open_d := INF
	for st in world.structures:
		if not Doors.is_dwelling(defs, st):
			continue
		var r := Doors.rect(defs, st)
		var d: float = (Vector2(r.get_center()) - Vector2(pc.pos)).length()
		if r.has_point(pc.pos):
			d = 0.0
		if d > SLEEP_HINT_REACH:
			continue
		if Doors.lives_in(world, defs, st, pc):
			if d < mine_d:
				mine = st
				mine_d = d
		elif bool(Doors.door(world, defs, st, pc).open):
			if d < open_d:
				open = st
				open_d = d
		else:
			shut = true
	var words := ""
	var pick = mine if mine != null else open
	if pick != null:
		var label := String(defs.get_def("structures", pick.type).label).to_lower()
		var r := Doors.rect(defs, pick)
		var d := int(ceilf(mine_d if mine != null else open_d))
		var where := " (you're in it)" if r.has_point(pc.pos) else ((" (%d tiles %s)" % [d, Places.bearing(Rect2i(pc.pos, Vector2i.ONE), r.get_center())]) if d > 1 else " (beside you)")
		words = ("Sleep, best in your %s%s." % [label, where]) if mine != null else ("Sleep, best in the %s%s: its door is open to you." % [label, where])
	elif shut:
		words = "Find somewhere to sleep."   # 0.85 (playtest: remove "their doors are shut to you" when exhausted)
	else:
		words = "Sleep where you can: a roof and a fire make it better."
	_sleep_memo = [words, key]
	return words


## 0.59 (playtest: "Drink at the stream, or from the waterskin" while Yara carried nothing to
## drink, and there is no waterskin): what Drink would find, as it looks (Commands._satisfy):
## water beside you, then what you carry, then a store of yours beside you; else where the
## nearest water is. Asked every frame by the status line: kept for the tile, the game minute
## and the pack's size.
var _drink_memo := ["", null]

func _drink_hint() -> String:
	var pc := world.pc_entity()
	if pc.pos == null:
		return ""
	var key := [pc.pos, world.time / 60, pc.inventory.size()]
	if _drink_memo[1] == key:
		return _drink_memo[0]
	var words := ""
	for dy in range(-1, 2):
		for dx in range(-1, 2):
			var p: Vector2i = pc.pos + Vector2i(dx, dy)
			if words != "" or not world.map.in_bounds(p):
				continue
			var t: Dictionary = defs.get_def("terrain", world.map.terrain_at(p))
			if float(t.get("properties", {}).get("hydration", 0.0)) > 0.0:
				var tl := String(t.get("label", "water")).to_lower()
				words = ("Tap Drink: the %s are beside you." if tl.ends_with("s") else "Tap Drink: the %s is beside you.") % tl   # 0.93: reeds are drunk from too
			var ws = world.structure_at(p)
			if words == "" and ws != null and float(defs.get_def("structures", ws.type).get("properties", {}).get("hydration", 0.0)) > 0.0:
				words = "Tap Drink: the %s is beside you." % String(defs.get_def("structures", ws.type).label).to_lower()
	if words == "":
		for st in pc.inventory:
			if float(defs.get_def("items", st.item).get("properties", {}).get("hydration", 0.0)) > 0.0:
				words = "Tap Drink: you carry %s." % defs.count_words(String(st.item), int(st.qty))
				break
	if words == "":
		var store = Commands.store_near(world, defs, pc.pos)
		if store != null and Theft.owner(world, defs, store, pc) == "":
			for st in store.storage:
				if float(defs.get_def("items", st.item).get("properties", {}).get("hydration", 0.0)) > 0.0:
					words = "Tap Drink: the store beside you has %s." % defs.item_words(String(st.item), int(st.qty))
					break
	if words == "":
		var spot := AI.nearest_drink_spot(world, defs, pc.pos)
		var far := ""
		if spot.x >= 0:
			var d := int(ceilf((Vector2(spot) - Vector2(pc.pos)).length()))
			far = " The nearest is %d tiles %s." % [d, Places.bearing(Rect2i(pc.pos, Vector2i.ONE), spot)] if d > 1 else ""
		words = "Nothing to drink carried: find the stream or a well.%s" % far
		var kept := _water_kept_words(pc)   # 0.63 (finding 25): where home keeps its water
		if kept != "":
			words = "Nothing to drink carried or beside you: %s.%s" % [kept, far.replace(" The nearest is", " The nearest water is")]
	_drink_memo = [words, key]
	return words


## 0.63 (finding 25: water ran down to 3 in the hut by the granary with ~46 in the other): the
## nearest store at home holding something to drink, in words ("the hut 6 tiles north has 12
## water"), "" when none does.
func _water_kept_words(pc) -> String:
	var home := Places.home_id(world, pc)
	if home == "":
		return ""
	var best = null
	var best_n := 0
	var best_d := INF
	var best_item := ""
	for s in Places.stores(world, defs, Places.area(world, home)):
		var n := 0
		var item := ""
		for st in s.storage:
			if float(defs.get_def("items", st.item).get("properties", {}).get("hydration", 0.0)) > 0.0 \
					and float(defs.get_def("items", st.item).get("properties", {}).get("nutrition", 0.0)) <= 0.0:
				n += int(st.qty)
				item = String(st.item)
		if n <= 0:
			continue
		var d: float = (Vector2(int(s.pos[0]), int(s.pos[1])) - Vector2(pc.pos)).length()
		if d < best_d:
			best = s
			best_n = n
			best_d = d
			best_item = item
	if best == null:
		return ""
	var at := Vector2i(int(best.pos[0]), int(best.pos[1]))
	var d := int(ceilf(best_d))
	return "the %s %s has %s" % [String(defs.get_def("structures", best.type).label).to_lower(),
			("%d tiles %s" % [d, Places.bearing(Rect2i(pc.pos, Vector2i.ONE), at)]) if d > 1 else "beside you", defs.count_words(best_item, best_n)]


## 0.60 (playtest: "Eat something." with nothing to eat carried): what Eat would find, as the
## thirst hint does: what you carry, then a store of yours beside you; else the nearest store at
## home that holds food, and how far. Kept for the tile, the game minute and the pack's size.
var _eat_memo := ["", null]

func _eat_hint() -> String:
	var pc := world.pc_entity()
	if pc.pos == null:
		return "Eat something."
	var key := [pc.pos, world.time / 60, pc.inventory.size()]
	if _eat_memo[1] == key:
		return _eat_memo[0]
	var food := func(item: String) -> bool: return float(defs.get_def("items", item).get("properties", {}).get("nutrition", 0.0)) > 0.0
	var words := ""
	# 0.62.1 (playtest: "you carry 3 turnips" with 10 roots carried too): every food carried, in the
	# pack's order, each counted once across its stacks
	var carried := {}
	var order := []
	for st in pc.inventory:
		if food.call(String(st.item)):
			if not carried.has(String(st.item)):
				carried[String(st.item)] = 0
				order.append(String(st.item))
			carried[String(st.item)] += int(st.qty)
	if not order.is_empty():
		var bits := []
		for item in order.slice(0, 4):
			bits.append(defs.count_words(item, int(carried[item])))
		if order.size() > 4:
			bits.append("%d more kinds" % (order.size() - 4))
		words = "Tap Eat: you carry %s." % Work.list_words(bits)
	if words == "":
		var store = Commands.store_near(world, defs, pc.pos)
		if store != null and Theft.owner(world, defs, store, pc) == "":
			for st in store.storage:
				if food.call(String(st.item)):
					words = "Tap Eat: the store beside you has %s." % defs.item_words(String(st.item), int(st.qty))
					break
	if words == "":
		var home := Places.home_id(world, pc)
		var best = null
		var best_d := INF
		if home != "":
			for s in Places.stores(world, defs, Places.area(world, home)):
				if s.storage.any(func(st): return food.call(String(st.item))):
					var d: float = (Vector2(int(s.pos[0]), int(s.pos[1])) - Vector2(pc.pos)).length()
					if d < best_d:
						best = s
						best_d = d
		if best != null:
			var at := Vector2i(int(best.pos[0]), int(best.pos[1]))
			var d := int(ceilf(best_d))
			words = "Nothing to eat carried: the %s at home has food%s." % [String(defs.get_def("structures", best.type).label).to_lower(),
					(", %d tiles %s" % [d, Places.bearing(Rect2i(pc.pos, Vector2i.ONE), at)]) if d > 1 else ", beside you"]
		else:
			words = "Nothing to eat carried, and none in the stores at home: gather, hunt, or trade for some."
	_eat_memo = [words, key]
	return words


## 0.38 playtest ("being able to zip around carrying 125 kilos seems wrong"): how a
## handcart's load sets the pace (Inventory.pace_mult), or "" with no cart.
## "Loaded handcart: walking at 70% pace." / "half pace" when full / "full pace" when empty.
## 1.2: the toast for taking a set-down cart back up, naming the carrier (a handcart, or a sumpter pack).
func _took_back_words(ev: Dictionary) -> String:
	var word := EventText._carrier_word(defs, String(preload("res://sim/systems/carts.gd").carrier_of(defs, ev.data.get("items", {}))))
	return "Took the handcart back up." if word == "handcart" else "Took the %s back up." % word


func _cart_pace_words(e) -> String:
	var share := Inventory.cart_load(defs, e)
	if share < 0.0:
		return ""
	var pct := roundi(100.0 / Inventory.pace_mult(defs, e))
	var what := EventText._carrier_word(defs, Inventory.carrier(defs, e.inventory))   # 1.2: or a sumpter pack
	if pct >= 100:
		return "Empty %s: walking at full pace." % what
	return "%s %s: walking at %s pace." % ["Full" if share >= 0.995 else "Loaded", what, "half" if pct <= 50 else "%d%%" % pct]


## 0.87 (playtest: "94% handcart icon looks like the handcart is 94% full. Maybe do load % in black
## then movement penalty % as a movement icon then a red number"): the Pack's chips for a carried
## handcart: [cart] how full it is, in ink; then, while the load slows you, [pace] what it takes off
## your pace, in red ("−6%"). [] with no cart.
func _cart_chips(e) -> Array:
	var share := Inventory.cart_load(defs, e)
	if share < 0.0:
		return []
	var out := [{"icon": UI.icon(defs, Inventory.carrier(defs, e.inventory)), "text": "%d%%" % roundi(share * 100.0), "tone": "plain"}]   # (1.2: the pack's own picture for a sumpter pack)
	var slow := 100 - roundi(100.0 / Inventory.pace_mult(defs, e))
	if slow > 0:
		out.append({"id": "pace", "text": "%s%d%%" % [Rows.MINUS, slow], "tone": "bad"})
	return out


## 0.66: what worn armour and a shield on the arm take off your pace (Movement.burden), or "".
func _armour_pace_words(e) -> String:
	var b: float = Movement.burden(defs, e)
	if b <= 0.0005:
		return ""
	return "Armour: walking at %d%% pace (Strength %d carries it%s)." % [roundi(100.0 * (1.0 - b)), int(e.attributes.get("strength", 10)),
			" well" if int(e.attributes.get("strength", 10)) > 10 else (" hard" if int(e.attributes.get("strength", 10)) < 10 else "")]


## The cart's words and the armour's, together (the Character sheet's Carrying line).
func _pace_words(e) -> String:
	return " ".join(PackedStringArray([_cart_pace_words(e), _armour_pace_words(e)])).strip_edges()


## The status line's word on a cart, only when it slows you.
func _cart_status(e) -> String:
	return " (%s)" % _cart_pace_words(e).trim_suffix(".").to_lower() if Inventory.pace_mult(defs, e) > 1.005 else ""


## Turns new events about the character into messages: worse stages, waking, death.
## 0.84 (Kindness.built_for): what a household thinks of your share of a building raised for it.
func _built_thanks_words(ev: Dictionary) -> String:
	if not ev.data.has("pc"):
		return ""
	return " %s thinks the better of you for your part in it (+%d)." % [_cap(EventText._place(world, String(ev.data.get("place", "")))), int(ev.data.pc)]


var _cov_told := {}   # 0.84: village id -> the day its covenant was last said on coming in
var _why_told := {}   # 0.99: "attacker|target" -> when a fight's reason was last toasted
const WHY_SIGHT := 20   # (Sight's sight: the fights you can see)


## 0.99 (playtest: "In both instances I was like wtf why did I attack that person... most players will
## just be confused"): a fight you're in or can see says why it began (EventText.fight_why), once a
## pair an hour.
func _fight_why_toast(ev: Dictionary) -> void:
	var words := EventText.fight_why(ev, world, defs)
	if words == "":
		return
	var pc := world.pc_entity()
	var who: Array = ev.who
	var key := "%d|%d" % [int(who[0]), int(who[1])]
	if world.time - int(_why_told.get(key, -Clock.DAY)) < Clock.HOUR:
		return
	var yours: bool = who.has(pc.id) or int(ev.data.get("ally", -1)) == pc.id
	if not yours:
		if pc.pos == null:
			return
		for id in who:
			var o = world.entities.get(int(id))
			if o == null or o.pos == null or maxi(absi(o.pos.x - pc.pos.x), absi(o.pos.y - pc.pos.y)) > WHY_SIGHT:
				return
	_why_told[key] = world.time
	hud.toast(words, Palette.DANGER if who.has(pc.id) and int(who[1]) == pc.id else Palette.TEXT, 7.0)


## 0.99: someone a village drove out, taken back in: at home, where you are, or by someone you know.
func _taken_back_toast(ev: Dictionary) -> void:
	var words := EventText.taken_back(ev, world, defs)
	if words == "":
		return
	var pc := world.pc_entity()
	var known := false
	for id in ev.who:
		if int(id) == pc.id or Social.opinion(world, pc.id, int(id)) >= 20.0:
			known = true
	if known or _my_place(String(ev.data.get("to", ""))):
		hud.toast(words, Palette.TEXT, 8.0)


func _announce_events() -> void:
	var pc := world.pc_entity()
	if world.events_purged != _purged_seen:
		_seen_events = maxi(0, _seen_events - (world.events_purged - _purged_seen))
		_purged_seen = world.events_purged
	var broke := []   # 0.94: your own tools broken in this batch (said last, below)
	while _seen_events < world.events.size():
		var ev: Dictionary = world.events[_seen_events]
		_seen_events += 1
		_float_event(ev)  # 0.11: a word over the head of whoever did it
		if ev.kind in NAME_EVENTS:   # 0.64 (playtest: "named cats are still 'Stray cat' on the map"): the map's label follows at once
			map_view.refresh_names(ev.get("who", []))
		if ev.kind == "engaged":
			_fight_why_toast(ev)
		elif ev.kind == "moved_in" and ev.data.has("banned"):
			_taken_back_toast(ev)
		if _announce_combat(ev):  # slice 3: hits, kills, wounds, flight (the actor is often an animal)
			continue
		_note_mine(ev)
		var mine := _mine(ev)   # 0.50.3: one rule for what is said aloud (about the player, their home, their things)
		match ev.kind:  # about the homestead's things, not a person
			"passing_through":
				if mine and world.entities.has(ev.who[0]):
					hud.toast("A stranger is passing through: %s." % world.entities[ev.who[0]].name, Palette.TEXT, 4.0)
				continue
			"graves_move_failed":   # 0.97 (sim/systems/graves.gd): the work done, but something stood on the new ground
				if int(ev.data.get("by", -1)) == pc.id or String(ev.data.get("place", "")) == Places.home_id(world, pc):
					hud.toast(EventText.told(ev, world, defs), Palette.DANGER, 8.0)
				continue
			"settled":  # 0.38 playtest: someone has moved into a village nobody lived in
				if ev.data.get("empty", false):
					if ev.who.has(pc.id):
						hud.toast("%s is your home now: it stood empty. Its store, its fire, and its beds are yours to keep." % EventText._place(world, String(ev.data.get("place", ""))), Palette.GOOD, 7.0)
					elif mine:
						hud.toast(EventText.told(ev, world, defs), Palette.GOOD, 7.0)
					continue
			"built":   # 0.84: a building you put work into for another household, finished by someone else
				if ev.data.has("pc") and not ev.who.has(pc.id):
					hud.toast("The %s at %s is built.%s" % [String(defs.get_def("structures", String(ev.data.type)).get("label", "building")).to_lower(),
							EventText._place(world, String(ev.data.get("place", ""))), _built_thanks_words(ev)], Palette.GOOD, 5.0)
					continue
			"born":   # 0.84: a child born at home (yours: the birth card, view/birth_card.gd)
				if mine:
					hud.toast(EventText.told(ev, world, defs), Palette.GOOD, 5.0)
				continue
			"spell_grew":   # 0.82: one of your spells grown by use (Magic._grow): yours only
				if ev.who.has(pc.id):
					hud.toast("Your %s has grown: %s." % [EventText.spell_label(defs, String(ev.data.get("spell", ""))).to_lower(), Magic.mod_text(defs, String(ev.data.get("spell", "")), String(ev.data.get("mod", "")))], Palette.GOOD, 7.0)
				continue
			"hollow_land", "ash_sown", "let_god_go":   # 0.86 (sim/systems/hollow.gd): the descent, at home
				if String(ev.data.get("place", "")) == Places.home_id(world, pc):
					hud.toast(EventText.told(ev, world, defs), Palette.CASTER, 6.0)   # magic's purple: hearth stays for the few
				continue
			"spurned_dark":   # 0.82: an offer of hollow magic refused (systems/tutor.gd)
				if ev.who.size() > 1 and int(ev.who[1]) == pc.id:
					hud.toast(EventText.told(ev, world, defs), Palette.DANGER, 7.0)
				continue
			"prayer_answered":   # 0.81 (systems/gods.gd): real but rare
				if ev.who.has(pc.id):
					hud.toast("Your prayer to %s is answered: %s. It cost %d favour." % [Gods.name_of(defs, String(ev.data.get("g", ""))), String(Gods.god(defs, String(ev.data.get("g", ""))).get("answer_words", "a blessing")), int(Gods.cfg(defs).get("answer_cost", 0))], Palette.GOOD, 7.0)   # (0.97: what it cost, as the Faith log says)
				elif mine:
					hud.toast(EventText.told(ev, world, defs), Palette.GOOD, 6.0)
				continue
			"shrine_wronged":   # 0.86 (Gods.shrine_wronged): yours, or your village's shrine
				if ev.who.has(pc.id) or mine:
					hud.toast(EventText.told(ev, world, defs), Palette.DANGER, 7.0)
				continue
			"word_due":   # 0.95: the Anvil's warning, four hours before a promise or pledge lapses (Gods.warn_word)
				if ev.who.has(pc.id):
					hud.toast(_you(EventText.told(ev, world, defs), pc.name), Palette.WHY, 7.0)
				continue
			"taboo_broken":   # 0.81: your own only
				if ev.who.has(pc.id):
					hud.toast("You broke %s's taboo: %s. Favour lost, and %s." % [Gods.name_of(defs, String(ev.data.get("g", ""))), Gods.taboo_words(defs, String(ev.data.get("g", "")), String(ev.data.get("why", ""))),
							"those at home who follow %s think less of you" % Gods.name_of(defs, String(ev.data.get("g", ""))) if int(ev.data.get("n", 0)) > 0 else "it weighs on you"], Palette.DANGER, 7.0)
				continue
			"offering":   # 0.81: by hand at a shrine
				if ev.who.has(pc.id):
					hud.toast("You offer %s to %s. Favour %d." % [String(defs.get_def("items", String(ev.data.get("item", ""))).get("label", "it")).to_lower(), Gods.name_of(defs, String(ev.data.get("g", ""))), Gods.favour(pc)], Palette.TEXT, 4.0)
				continue
			"turned_to":
				if ev.who.has(pc.id):
					hud.toast(EventText.told(ev, world, defs).replace(pc.name + " ", "You ").replace("You now follows", "You now follow").replace(" turned from them.", " turned from you."), Palette.TEXT, 4.0)
				continue
			"set_alight", "fire_caught", "fire_put_out", "burned_down", "raze_begun", "razed", "salted", "rebuilt", "lantern_charged":   # 0.77 (systems/burning.gd)
				if mine:
					hud.toast(EventText.told(ev, world, defs), Palette.GOOD if ev.kind in ["fire_put_out", "rebuilt", "lantern_charged"] else Palette.DANGER, 6.0)
				continue
			"fire_out":
				if mine:
					hud.toast("%s has gone out." % Fire.out_words(defs, String(ev.data.type), true), Palette.TEXT, 4.0)   # 0.86: "The fire in the infirmary"
				continue
			"rotted":
				if mine:
					hud.toast(EventText.told(ev, world, defs), Palette.DANGER, 4.0)   # (0.54: a sapling wilts)
				continue
			"planting_grew", "planting_died":   # 0.54 (systems/saplings.gd)
				if mine:
					hud.toast(EventText.told(ev, world, defs), Palette.GOOD if ev.kind == "planting_grew" else Palette.DANGER, 5.0)
				continue
			"browser_came":   # 0.94 (systems/wildlife.gd): a rabbit or deer at a young planting of yours or about home
				if mine:
					hud.toast(EventText.told(ev, world, defs), Palette.DANGER, 7.0)   # (a threat to the plantings: red for bad, not the rare hearth)
				continue
			"rumour":
				if not ev.data.has("from"):  # (word a calling friend brings is said with their visit)
					hud.toast(EventText.told(ev, world, defs), Palette.TEXT, 6.0)
				continue
			"too_spent":  # 0.40: the Magic stance stops before a bolt could kill the caster
				if ev.who.has(pc.id):
					hud.toast("Too cold to cast again: you fight on with what's in hand.", Palette.DANGER, 4.0)
				continue
			"raid_foiled":  # 0.83.2: raiders seen off near a village (Raids.stopped): its thanks, once a raid
				if bool(ev.data.get("g", false)) and ev.who.size() > 1 and int(ev.who[1]) == pc.id:
					var th = pc.ai.get("thanked", {}).get(String(ev.data.get("place", "")))
					if not (th is Array and th.size() >= 2 and int(th[0]) < int(ev.t)):   # (the first of the raid only)
						hud.toast("%s is grateful: you saw off the raiders." % _cap(EventText._place(world, String(ev.data.get("place", "")))), Palette.GOOD, 6.0)
				continue
			"healer_thanked":  # 0.40: the travelling healer
				if ev.who.size() > 1 and int(ev.who[1]) == pc.id:
					hud.toast(EventText.told(ev, world, defs).replace(" " + pc.name + " ", " you "), Palette.GOOD, 6.0)
				continue
			"heard":  # 0.38: news that matters is said aloud; the rest waits in Menu → News
				if bool(ev.data.get("loud", false)):
					hud.toast(EventText.told(ev, world, defs), Palette.TEXT, 7.0)
				continue
			"chatted":  # 0.99 (chat_wears): the day's third chat with someone says they've talked enough
				if ev.who.has(pc.id) and ev.who.size() > 1 and int(ev.data.get("n", 1)) >= Social.CHAT_TIRED:
					var talked_with = world.entities.get(int(ev.who[1]) if int(ev.who[0]) == pc.id else int(ev.who[0]))
					if talked_with != null:
						hud.toast("%s is getting a bit tired of talking to you." % talked_with.name, Palette.TEXT, 5.0)
				continue
			"shared_kill":  # 1.1 (hf_share_kill): big game you brought home
				if not ev.who.is_empty() and int(ev.who[0]) == pc.id:
					hud.toast("Your household thinks the better of you for the %s you brought home." % EventText._animal(defs, ev.data), Palette.GOOD, 5.0)
				continue
			"lent_a_hand":  # 0.20: your work on someone else's field
				if ev.who.has(pc.id):
					var where: String = EventText._place(world, String(ev.data.get("place", "")))
					hud.toast(("The harvest goes to %s's store. " % where if ev.data.get("work", "") == "harvest" else "") + ("They'll think the better of you for it." if ev.data.get("thanked", false) else "That's enough help for one day."), Palette.GOOD, 5.0)
					continue
			"hosted":  # 0.45: a night under your roof (a meal or a drink passes quietly)
				if ev.who.has(pc.id) and String(ev.data.get("what", "")) == "bed":
					hud.toast(EventText.told(ev, world, defs) + " They'll think the better of you for it%s." % (", and say so at home" if int(ev.data.get("trader", 0)) > 0 else ""), Palette.GOOD, 6.0)
				continue
			"farming_came":  # 0.21
				hud.toast(EventText.told(ev, world, defs) + " Look in your hut's store.", Palette.GOOD, 10.0)
				continue
			"theft":  # 0.22
				if ev.who.size() > 0 and ev.who[0] == pc.id and bool(ev.data.get("seen", false)):
					hud.toast("%s saw you take it. Word will get round %s." % [_cap(Work.list_words(ev.who.slice(1).map(func(id): return world.entities[int(id)].name if world.entities.has(int(id)) else "someone"))), EventText._place(world, String(ev.data.get("place", "")))], Palette.DANGER, 7.0)
				continue
			"theft_found":
				if mine:
					hud.toast(EventText.told(ev, world, defs).replace(pc.name, "you"), Palette.DANGER, 7.0)
				continue
			"boat_taken":  # 0.88: a boat taken (Theft.boat_taken)
				if ev.who.size() > 0 and ev.who[0] == pc.id:
					var named := func(ids): return Work.list_words(ids.map(func(id): return world.entities[int(id)].name if world.entities.has(int(id)) else "someone"))
					var fought: Array = ev.data.get("fought", [])
					var shouted: Array = ev.data.get("shouted", [])
					if not fought.is_empty():
						hud.toast("%s saw you take it, and come%s at you!" % [_cap(named.call(fought)), "s" if fought.size() == 1 else ""], Palette.DANGER, 7.0)
					elif bool(ev.data.get("seen", false)):
						hud.toast("%s saw you take it%s. Word will get round." % [_cap(named.call(ev.who.slice(1))), (": \"Thief!\"" if not shouted.is_empty() else "")], Palette.DANGER, 7.0)
					elif bool(ev.data.get("suspected", false)):
						hud.toast("Nobody saw, but they'll miss it at once, and they knew you were about.", Palette.TEXT, 6.0)   # (a quiet note: the teeth come if someone saw)
					for id in shouted:
						map_view.float_text(int(id), "Thief!", Palette.DANGER)
				continue
			"assaulted":  # 0.50.3: an unprovoked attack (Combat._assault)
				if ev.who.size() > 2 and ev.who[0] == pc.id:
					hud.toast("%s saw you do it. Word will get round." % _cap(Work.list_words(ev.who.slice(2).map(func(id): return world.entities[int(id)].name if world.entities.has(int(id)) else "someone"))), Palette.DANGER, 7.0)
					continue
			"tainted":  # 0.46: seen poisoning
				if ev.who.size() > 1 and ev.who[0] == pc.id:
					hud.toast("%s saw you do it. They will hate you for it, and tell others." % _cap(Work.list_words(ev.who.slice(1).map(func(id): return world.entities[int(id)].name if world.entities.has(int(id)) else "someone"))), Palette.DANGER, 7.0)
				continue
			"poison_spotted":  # 0.94: you saw a villager poison a store or well (systems/parity.gd)
				if ev.who.size() > 1 and int(ev.who[1]) == pc.id:
					hud.toast(EventText.told(ev, world, defs).replace(pc.name + " saw", "You saw"), Palette.DANGER, 7.0)
				continue
			"poison_told", "poison_confronted":  # 0.94
				if ev.who.size() > 0 and int(ev.who[0]) == pc.id:
					hud.toast(EventText.told(ev, world, defs).replace(pc.name + " told", "You told").replace(pc.name + " confronted", "You confronted").replace("came at them", "came at you"),
							Palette.DANGER if bool(ev.data.get("fights", false)) else Palette.TEXT, 6.0)
				continue
			"poison_found":  # 0.46
				if mine:
					hud.toast(EventText.told(ev, world, defs).replace(pc.name, "you"), Palette.DANGER, 7.0)
				continue
			"took_apart":  # 0.46
				if ev.who.size() > 0 and ev.who[0] == pc.id:
					hud.toast(EventText.told(ev, world, defs).replace(pc.name + " took", "You took"), Palette.GOOD, 5.0)
				continue
			"learned_lore":  # 0.46
				if ev.who.size() > 0 and ev.who[0] == pc.id:
					hud.toast(EventText.lore_toast(String(ev.data.get("lore", ""))), Palette.GOOD, 7.0)   # 0.68: the lore by its own name
				continue
			"discovered":  # 0.28: something new for the almanac
				var keys: Array = ev.data.get("keys", [])
				if not keys.is_empty() and _almanac_seeded:
					var names := PackedStringArray()
					for k in keys.slice(0, 3):
						names.append(almanac.label(String(k)))
					hud.toast("New in the almanac: %s%s. (Menu → Almanac)" % [", ".join(names), "" if keys.size() <= 3 else " and %d more" % (keys.size() - 3)], Palette.GOOD, 5.0)
				_almanac_seeded = true   # (the first look of a session fills in what was already around: no fanfare)
				continue
			"asked_share":  # 0.50: pulling your weight (sim/systems/share.gd)
				if not mine:
					pass
				elif ev.who.size() > 1 and int(ev.who[0]) == pc.id:
					var asker = world.entities.get(int(ev.who[1]))
					hud.toast("%s: \"You've been idle while the house works. Do your share%s\"" % [asker.name if asker != null else "A housemate",
							", or find somewhere else to live." if ev.data.get("last", false) else "."], Palette.DANGER if ev.data.get("last", false) else Palette.TEXT, 9.0)
				elif ev.who.size() > 1:
					hud.to_bell(EventText.told(ev, world, defs), Palette.MUTED)   # 0.73: someone else asked: the bell only
				continue
			"told_to_leave", "driven_out", "set_upon":  # 0.54: a village against magic (sim/systems/bent.gd)
				# 0.96 (playtest: "I didn't break the covenant, Mabel did. And I didn't ask Mabel to leave"): who[1] is
				# the one told; who[0] the teller, the player only when they chose it (the head's card, Tell them to leave)
				if ev.kind == "told_to_leave" and ev.who.size() > 1 and int(ev.who[0]) == pc.id:
					var told_one = world.entities.get(int(ev.who[1]))
					hud.toast("You told %s to leave %s: %s" % [told_one.name if told_one != null else "them", Places.label(world, String(ev.data.get("place", ""))),
							"they move out within a few days." if bool(ev.data.get("lives", false)) else "they are barred from it for a while."], Palette.TEXT, 8.0)
				elif ev.who.size() > 1 and int(ev.who[1]) == pc.id:
					var told_why := "You've broken its covenant once too often. %s" if ev.data.has("cov") else "They saw you cast. Be wary of village covenants. %s"
					if ev.data.has("hd"):   # 0.97: its head sent you away (most of the village think ill of you: sim/systems/expel.gd)
						told_why = "%s " + "You have %d days to find somewhere else to live; stay on and you'll be driven out." % int(Bent.cfg(defs).get("hostile", {}).get("leave_days", 3))
					var lines := {"told_to_leave": told_why % EventText.told(ev, world, defs),
							"driven_out": "%s Stay away a while: they'll set on you if they find you there." % EventText.told(ev, world, defs),
							"set_upon": EventText.told(ev, world, defs)}
					hud.toast(String(lines[ev.kind]), Palette.DANGER, 10.0)
				elif mine:
					hud.toast(EventText.told(ev, world, defs), Palette.DANGER if ev.kind == "set_upon" else Palette.TEXT, 8.0)
				continue
			"let_go":  # 0.96: the head's card let a breaker off (sim/systems/expel.gd)
				if int(ev.who[0]) == pc.id:
					hud.toast(EventText.told(ev, world, defs).replace(pc.name + " ", "You "), Palette.TEXT, 6.0)
				continue
			"turned_out":  # 0.50
				if int(ev.who[0]) == pc.id:
					hud.toast("Your village has turned you out. Ask to move in somewhere else, or strike out on your own.", Palette.DANGER, 12.0)
				elif mine:
					hud.toast(EventText.told(ev, world, defs), Palette.TEXT, 8.0)
				continue
			"exodus":  # 0.52: a group left a crowded village: said only when it was the player's own (`_mine`)
				if mine:
					hud.toast(EventText.told(ev, world, defs), Palette.TEXT, 10.0)
				continue
			"stray_stole":  # 0.96: a fed stray raided a store at home (sim/systems/strays.gd)
				if String(ev.data.get("place", "")) == Places.home_id(world, pc) and String(ev.data.get("place", "")) != "":
					hud.toast(EventText.told(ev, world, defs) + " Keep the stores watched, or the stray fed.", Palette.TEXT, 6.0)
				continue
			"moved":  # 0.28: someone has come to live with you, or left
				var home_id := Places.home_id(world, pc)
				if mine:
					hud.toast(EventText.told(ev, world, defs), Palette.GOOD if String(ev.data.get("to", "")) == home_id else Palette.TEXT, 8.0)
				continue
			"feast":  # 0.39: a feast you sat down to (systems/comfort.gd)
				if ev.who.has(pc.id):
					hud.toast(EventText.told(ev, world, defs).replace(pc.name + " held", "You held").replace(" " + pc.name, " you") + " Everyone there will be glad of it for days.", Palette.GOOD, 8.0)
				continue
			"raiders_near":  # 0.79: raiders for home (or where you stand) come into sight: once a raid (Raids.came_in)
				hud.toast(EventText.told(ev, world, defs), Palette.DANGER, 9.0)
				continue
			"far_band":  # 0.19: trouble, or neighbours: a hungry band has come onto the map
				hud.toast(EventText.told(ev, world, defs) + " Hungry people raid.", Palette.DANGER, 9.0)
				continue
			"moved_beds":  # 0.74: a couple at home under one roof now (Places._together)
				if ev.who.size() > 1 and ev.who.has(pc.id):
					var moved := int(ev.who[0]) == pc.id
					var mate = world.entities.get(int(ev.who[1] if moved else ev.who[0]))
					var where := String(defs.get_def("structures", String(ev.data.get("type", ""))).get("label", "house")).to_lower()
					if mate != null and int(ev.data.get("both", 0)) == 1:
						hud.toast("You and %s sleep in a %s together now." % [mate.name, where], Palette.GOOD, 5.0)
					elif mate != null and moved:
						hud.toast("You sleep in the %s now, beside %s." % [where, mate.name], Palette.GOOD, 5.0)
					elif mate != null:
						hud.toast("%s sleeps in your %s now, beside you." % [mate.name, where], Palette.GOOD, 5.0)
				continue
			"settled_in", "went_home":  # 0.56: someone who came from far off feels at home now, or couldn't settle
				if mine or (ev.who.size() > 0 and not Social.bonds_between(world, pc.id, int(ev.who[0]), "partner").is_empty()):
					hud.toast(EventText.told(ev, world, defs), Palette.GOOD if ev.kind == "settled_in" else Palette.TEXT, 8.0)
				continue
			"sought_out":  # 0.59: someone who has heard of you has come to ask
				hud.toast(EventText.told(ev, world, defs).replace(" " + pc.name + " ", " you ").replace("of them", "of you"), Palette.GOOD, 9.0)
				continue
			"visit":  # 0.17: a friend has come to see you
				var news: Dictionary = ev.data.get("news", {})
				hud.toast(EventText.told(ev, world, defs).replace(" " + pc.name, " you") + ("" if news.is_empty() else " " + EventText.sentence({"kind": "rumour", "who": [], "data": news}, world, defs)), Palette.GOOD, 9.0)
				continue
			"favour":  # 0.17: someone did you a kindness
				if ev.who.size() > 1 and ev.who[1] == pc.id:
					hud.toast(EventText.told(ev, world, defs).replace(" " + pc.name + " ", " you "), Palette.GOOD, 5.0)
					continue
			"trader_came":  # slice 7: a trader from beyond the map is on the road in
				if mine:
					hud.toast(EventText.told(ev, world, defs), Palette.TEXT, 6.0)
				continue
			"partner_waits", "partner_met":  # 0.57: your partner calling with a trader's round waits for you
				if ev.who.size() > 1 and int(ev.who[1]) == pc.id:
					hud.toast(EventText.told(ev, world, defs).replace(" " + pc.name + ",", " you,").replace(" " + pc.name + ".", " you."), Palette.HEARTH, 7.0)
				continue
			"round_called":  # 0.85: a village's own trader has come to the player's home to trade
				if mine:
					hud.toast(EventText.told(ev, world, defs), Palette.TEXT, 6.0)
				continue
			"round_set", "round_back":  # 0.88: a round the player sent from home sets out, and comes home
				if mine and int(ev.data.get("asked", 0)) == 1:
					hud.toast(EventText.told(ev, world, defs), Palette.HEARTH if ev.kind == "round_back" else Palette.TEXT, 6.0)
				continue
			"trader_at":  # slice 7: ...and has reached the player's home (or wherever the player is)
				if mine:
					hud.toast(EventText.told(ev, world, defs), Palette.TEXT, 6.0)
				continue
			"joined":  # slice 7: someone from a hungry far place has been taken in (word of it reaches the player)
				if ev.data.has("from_name"):
					if mine:
						hud.toast(EventText.told(ev, world, defs), Palette.HEARTH, 6.0)
					continue
			"offered":  # 0.12: someone has come over with an offer
				_open_offer.call_deferred()
				continue
			# 0.39: the storyteller (sim/systems/story.gd, petitions.gd)
			"petitioned":
				hud.toast(EventText.told(ev, world, defs) + " Tap Talk to answer.", Palette.HEARTH, 8.0)
				_open_petition.call_deferred()
				continue
			"petition_passed":   # 0.72: an ask for help whose need passed before it was answered (sim/systems/asks.gd `stale`)
				if int(ev.data.get("unbrought", 0)) != 1:
					hud.toast(EventText.told(ev, world, defs).replace(pc.name + "'s", "your"), Palette.TEXT, 6.0)
				continue
			"petition_lapsed", "demand_refused", "tribute_refused", "plea_refused", "handed_over":
				hud.toast(EventText.told(ev, world, defs).replace(pc.name + " ", "You ").replace(pc.name + "'s", "your"), Palette.DANGER if ev.kind in ["demand_refused", "petition_lapsed", "tribute_refused"] else Palette.TEXT, 7.0)
				continue
			"paid_off", "paid_tribute", "plea_given", "took_in", "turned_away", "gift_came", "outbreak_over":
				if not mine:
					continue   # (a village's own dealings: in the log, not said aloud)
				hud.toast(EventText.told(ev, world, defs).replace(pc.name + " ", "You ").replace(pc.name + "'s", "your"), Palette.GOOD if ev.kind in ["gift_came", "took_in"] else Palette.TEXT, 7.0)
				continue
			"pledge_kept", "pledge_broken", "let_down_died", "let_down_lost", "help_answered":   # 0.50 (sim/systems/asks.gd)
				if ev.kind != "help_answered" or String(ev.data.get("choice", "")) != "go":
					hud.toast(EventText.told(ev, world, defs).replace(pc.name + " ", "You ").replace(pc.name + "'s", "your").replace("'s ask of You ", "'s ask of you "), Palette.GOOD if ev.kind == "pledge_kept" else (Palette.DANGER if ev.kind in ["let_down_died", "let_down_lost"] else (Palette.DANGER if ev.kind == "pledge_broken" else Palette.TEXT)), 7.0)
				continue
			"promise_broken", "promise_lapsed":   # (0.63: lapsed, the work done by others first)
				if ev.who.has(pc.id):
					hud.toast(EventText.told(ev, world, defs).replace(pc.name + "'s promised", "your promised"), Palette.DANGER if ev.kind == "promise_broken" else Palette.TEXT, 6.0)
				continue
			"raided":
				if mine:
					hud.toast(EventText.told(ev, world, defs), Palette.DANGER, 6.0)
				continue
			"sally", "sally_over":   # 0.66: out against a band, and what came of it (sim/systems/sally.gd)
				if mine and not (ev.kind == "sally" and not ev.who.is_empty() and int(ev.who[0]) == pc.id):
					var told_s: String = EventText.told(ev, world, defs)
					if not ev.who.is_empty() and int(ev.who[0]) == pc.id:
						told_s = told_s.replace(pc.name + "'s", "Your").replace(pc.name + " ", "You ")
					hud.toast(told_s, Palette.GOOD if String(ev.data.get("outcome", "")) in ["beaten", "scattered"] else (Palette.DANGER if int(ev.data.get("lost", 0)) > 0 else Palette.TEXT), 7.0)
				continue
			"band_order", "camp_roused", "camp_broken":   # 0.79: band orders (sim/systems/orders.gd)
				if ev.kind == "band_order" and not ev.who.is_empty() and int(ev.who[0]) == pc.id:
					continue   # (your own order: its button said so)
				if ev.kind == "camp_roused" and ev.who.has(pc.id):
					hud.toast(_you(EventText.told(ev, world, defs), pc.name), Palette.DANGER, 7.0)   # (woken by the watch: danger)
				elif ev.kind == "camp_broken" and ev.who.has(pc.id):
					hud.toast("Camp struck: the band follows you on.", Palette.TEXT, 4.0)
				continue
			"defend_answered", "defend_there", "defend_kept", "defend_failed", "defend_stood":   # 0.69: a call to arms between pact partners (sim/systems/defend.gd)
				if mine and not (ev.kind == "defend_answered" and ev.who.has(pc.id)):   # (your own answer was said on the card)
					var told_d: String = _you(EventText.told(ev, world, defs), pc.name)
					if ev.kind == "defend_there" and not ev.who.has(pc.id) and String(ev.data.get("p", "")) == Places.home_id(world, pc):
						told_d += " " + AID_HINT   # 0.80: they take your orders
					hud.toast(told_d, Palette.GOOD if ev.kind == "defend_kept" \
							else (Palette.DANGER if ev.kind == "defend_failed" else Palette.TEXT), 8.0)
				continue
			"aid_order":   # 0.80: orders to a band sent to help (sim/systems/defend.gd)
				if mine and not (not ev.who.is_empty() and int(ev.who[0]) == pc.id):   # (your own: its button said so)
					hud.toast(_you(EventText.told(ev, world, defs), pc.name), Palette.TEXT, 5.0)
				continue
			"trip_out", "trip_there", "trip_over", "trip_left", "stand_in", "stand_in_over", "caravan_dealt", "caravan_abroad", "caravan_back", "seek_on":   # 0.67: your band (sim/systems/trip.gd)
				if mine:
					var told_t: String = _you(EventText.told(ev, world, defs), pc.name)
					hud.toast(told_t, Palette.GOOD if String(ev.data.get("outcome", "")) in ["raided", "traded", "traded_far", "hunted", "beaten", "scattered", "explored", "searched", "explored_far", "tended", "learned"] \
							else (Palette.DANGER if ev.kind == "trip_left" or String(ev.data.get("outcome", "")) in ["beaten_off", "fell"] else Palette.TEXT), 7.0)
				continue
			"band_grumbled", "band_challenged", "patrol_sent":   # 0.92: the permanent band (sim/systems/camp_band.gd)
				if mine and not (ev.kind == "band_challenged" and not ev.who.is_empty() and int(ev.who[0]) == pc.id):   # (your own challenge: its button said so)
					hud.toast(_you(EventText.told(ev, world, defs), pc.name), Palette.TEXT if ev.kind == "band_grumbled" else Palette.DANGER, 6.0)
				continue
			"founded_village":   # 0.85: founded with a band beside you, someone else at its head (your own founding: the card said it; 0.90: they ask you to join by a petition, so you're not among its founders here)
				if ev.who.has(pc.id) and not ev.who.is_empty() and int(ev.who[0]) != pc.id:
					hud.toast(_you(EventText.told(ev, world, defs), pc.name), Palette.GOOD, 8.0)
				continue
			"stepped_down":   # 0.85: a head stood down (sim/systems/trouble.gd)
				if mine:
					hud.toast(_you(EventText.told(ev, world, defs), pc.name), Palette.TEXT, 6.0)
				continue
			"clash", "help_asked", "help_sent", "decided", "grudge_formed", "grudge_ended", "went_after", "brawl", "made_peace", "new_head", "chased_off":   # 0.50 (sim/systems/trouble.gd, grudges.gd); 0.58 chased_off
				if ev.kind == "decided" and int(ev.data.get("si", -1)) == pc.id:
					continue   # 0.67: a stand-in's answer reaches you as word of it (News `decided`), when it does
				if mine:
					hud.toast(EventText.told(ev, world, defs), Palette.DANGER if ev.kind in ["clash", "grudge_formed", "went_after", "brawl"] else (Palette.GOOD if ev.kind in ["made_peace", "grudge_ended"] else Palette.TEXT), 6.0)
				continue
			"pact_made", "pact_ended", "word_broken", "word_kept", "tithe_paid", "tithe_missed", "grateful":   # 0.69: your village's pacts (sim/systems/pacts.gd)
				if ev.kind == "pact_made" and ev.who.has(pc.id) or ev.kind == "pact_ended" and String(ev.data.get("by", "")) != "" and String(ev.data.by) == Places.home_id(world, pc) and Pacts.player_heads(world, defs, String(ev.data.by)):
					continue   # (your own doing: its sheet said so)
				if ev.kind == "word_kept" or ev.kind == "word_broken" and String(ev.data.get("why", "")) in ["defend", "levy"]:
					continue   # (a call to arms answered: `defend_kept` / `defend_failed` said it, "word kept" / "word broken")
				if mine:
					hud.toast(EventText.told(ev, world, defs), Palette.GOOD if ev.kind in ["pact_made", "word_kept", "tithe_paid", "grateful"] else (Palette.DANGER if ev.kind in ["word_broken", "tithe_missed"] else Palette.TEXT), 6.0)
				continue
			"border_near", "let_be", "eat_chosen", "rebelled", "rebellion_over", "absorbed", "left_quarter", "stayed_quarter", "broke_away", "border_grew":   # 0.78: borders (sim/systems/culture.gd)
				if ev.kind == "stayed_quarter" or ev.kind == "left_quarter" and ev.who.has(pc.id):
					continue   # (your own answer: its sheet said so)
				if mine:
					var cw_home := Places.home_id(world, pc)
					var cw_lost: bool = ev.kind in ["border_near", "eat_chosen", "absorbed"] and String(ev.data.get("place", "")) == cw_home \
							or ev.kind == "rebelled" and String(ev.data.get("against", "")) == cw_home or ev.kind == "broke_away" and String(ev.data.get("from", "")) == cw_home
					var cw_won: bool = ev.kind == "absorbed" and String(ev.data.get("into", "")) == cw_home or ev.kind == "broke_away" and String(ev.data.get("place", "")) == cw_home \
							or ev.kind == "border_grew"
					hud.toast(EventText.told(ev, world, defs), Palette.DANGER if cw_lost else (Palette.GOOD if cw_won else Palette.TEXT), 6.0)
				continue
			"band_formed", "disbanded":  # slice 6: word of bands reaches the player (it's in the history)
				if mine:
					hud.toast(EventText.told(ev, world, defs), Palette.TEXT, 5.0)
				continue
			"band_demand", "band_recruited", "band_split", "band_stays":  # 0.77: bands grow teeth (sim/systems/bands.gd)
				if mine:   # (someone of home going over to a band is a loss)
					hud.toast(EventText.told(ev, world, defs).replace(pc.name + " ", "You "), Palette.DANGER if ev.kind == "band_recruited" or ev.kind == "band_demand" and String(ev.data.get("choice", "")) == "refused" else Palette.TEXT, 6.0)
				continue
			"overthrown", "new_leader", "left_group", "expelled", "joined_group":  # the player's own group
				if ev.kind == "joined_group" and int(ev.data.get("trip", 0)) == 1:
					continue   # 0.67: one joining your band: their answer was said where you asked (Talk, an offer)
				if mine:
					hud.toast(EventText.told(ev, world, defs), Palette.DANGER if ev.kind in ["overthrown", "left_group"] else Palette.TEXT, 5.0)
				continue
			"cat_came":  # 0.50: a stray cat at home for the mice (systems/vermin.gd)
				if mine:
					hud.toast("A stray cat has come for the mice in the stores. Fish or meat will help you encourage it to stay.", Palette.TEXT, 6.0)
				continue
			"quickened":   # 0.57: the field itself shows the quickening, whoever cast it (map_fx: drawn only where it's in view)
				map_view.quicken_fx(int(ev.data.get("field", -1)))
				continue
			"crop_ripe", "crop_failed", "blighted":  # slice 4: the fields at home, or in sight
				if mine:
					_announce_crop(ev)
				continue
			"restless_dead":   # 0.50: the dead walk where the land is worn by magic (in the history: said aloud)
				if mine:
					hud.toast(EventText.told(ev, world, defs), Palette.DANGER, 7.0)
				continue
			"livestock_soured":   # 0.50: as a starved animal is told
				if mine:
					hud.toast(EventText.told(ev, world, defs), Palette.DANGER, 5.0)
				continue
			"born_animal", "strayed", "livestock_killed", "livestock_starved":  # slice 5: the herd at home, or in sight
				if mine:
					_announce_livestock(ev)
				continue
			"entered_place":   # 0.84: a village's covenant, said as you come into it (once a day a village)
				if not ev.who.is_empty() and int(ev.who[0]) == pc.id:
					var ep := String(ev.data.get("place", ""))
					var ecw: String = Covenant.words(world, ep) if ep != Places.home_id(world, pc) else ""
					if ecw != "" and int(_cov_told.get(ep, -1)) != Clock.day(world.time):
						_cov_told[ep] = Clock.day(world.time)
						hud.toast("%s: %s" % [_cap(Villages.name_of(world, ep)), ecw.to_lower()], Palette.HEARTH, 5.0)
			"covenant_broken":   # 0.84 (sim/systems/covenant.gd)
				if int(ev.who[0]) == pc.id:
					hud.toast("They saw. %s You're thought less of for it." % Covenant.words(world, String(ev.data.get("place", ""))), Palette.DANGER, 7.0)
				elif mine:
					hud.to_bell(EventText.told(ev, world, defs), Palette.MUTED)
				continue
			"covenant_set":   # 0.84
				if mine and int(ev.who[0]) != pc.id:
					hud.toast(EventText.told(ev, world, defs), Palette.TEXT, 6.0)
				continue
			"challenged":   # 0.84: a head challenged (the player's own: the result; home's: said aloud; else the bell)
				if ev.who.has(pc.id):
					var me_won: bool = bool(ev.data.get("won", false)) == (int(ev.who[0]) == pc.id)
					hud.toast(EventText.told(ev, world, defs), Palette.GOOD if me_won else Palette.DANGER, 9.0)
				elif mine:
					hud.toast(EventText.told(ev, world, defs), Palette.HEARTH, 8.0)
				else:
					hud.to_bell(EventText.told(ev, world, defs), Palette.MUTED)
				continue
			"duel_begun":
				continue
			"snare_caught":   # 0.96: a rabbit walked into your snare where you could see (systems/snares.gd)
				if int(ev.data.get("by", -1)) == pc.id:
					hud.toast("A rabbit walked into your snare." if not bool(ev.data.get("broke", false)) else "A rabbit walked into your snare, and broke it.", Palette.GOOD if not bool(ev.data.get("broke", false)) else Palette.TEXT, 4.0)
				continue
			"worked_out":   # 0.35: a quarried rock is rubble now. 0.69.1 (playtest: grubbing out a berry bush left the bush drawn): the event names nobody, so it is repainted here, before the player's own (it never reached the tile under that filter)
				map_view.repaint_tile(Vector2i(int(ev.data.get("x", 0)), int(ev.data.get("y", 0))))
				continue
		if not ev.who.has(pc.id):
			continue
		match ev.kind:
			"made":
				_count_made(pc, ev)
				if bool(defs.get_def("processes", String(ev.data.get("process", ""))).get("searches", false)):
					hud.toast_after(", ".join(Quality.made_bits(defs, ev.data)), Palette.GOOD, 2.5)   # 0.43: a search's coin goes under what the search found
				else:
					hud.toast(", ".join(Quality.made_bits(defs, ev.data)), Palette.GOOD, 2.5)  # 0.30: "+1 fine spear, 1 pole saved"
			"work_stopped":
				hud.toast_after("Stopped: %s" % ev.data.why, Palette.TEXT, 5.0)   # 0.43: under the last round's find, not over it
			"tool_broke", "focus_broke":   # 0.91: a snare broke in use (Tools.wear_out). 0.94 (the designer: "my snare broke and all I saw was 'stopped, needs a snare'"): it was a muted line folded under the last round's catch, lost when the round's own catch came after it; now it is its own red toast, said once the batch is told, so it is the newest. A staff or idol cracking under a cast (Casting.used, `focus_broke`) had no toast at all: the same now
				if int(ev.who[0]) == pc.id:
					broke.append(_you(EventText.told(ev, world, defs), pc.name))
			"dropped_for_fight":   # 0.94: the handcart down as a fight starts (Carts.drop_for_fight)
				if ev.who.size() > 0 and int(ev.who[0]) == pc.id:
					hud.toast("You let go of the handcart to fight: it and the load are piled where you stood.", Palette.TEXT, 5.0)
			"took_back":   # 0.95: taken back up after the fight (Carts.player_minute)
				if ev.who.size() > 0 and int(ev.who[0]) == pc.id:
					hud.toast(_took_back_words(ev) if int(ev.data.get("cart", 0)) == 1 else "Took the load back up.", Palette.GOOD, 3.0)   # (1.2: or the sumpter pack)
			"dropped_where":   # 0.95: the fight over away from the pile: where it lies
				if ev.who.size() > 0 and int(ev.who[0]) == pc.id:
					hud.toast("Your %s is on a pile %d tiles %s: step beside it to take it back." % [EventText._carrier_word(defs, String(ev.data.get("c", ""))) if int(ev.data.get("cart", 0)) == 1 else "load", int(ev.data.get("d", 0)), String(ev.data.get("way", ""))], Palette.TEXT, 5.0)
			"spilled":   # 0.72.1: a full pack under way: the rest went on a pile at your feet (Work._spill_over), told once a run
				hud.toast_after("Pack full: the rest is piled here.", Palette.TEXT, 4.0)
			"singing_stopped":   # 1.1 (thornwall, systems/oaksong.gd)
				hud.toast("Stopped singing a thornwall: %s" % String(ev.data.get("why", "")), Palette.TEXT, 5.0)
			"paving_stopped":   # 0.53 (systems/paths.gd)
				hud.toast("Stopped %s %s: %s" % ["planning" if ev.data.has("plan") else "laying", EventText._a_path(defs, String(ev.data.get("path", ""))), String(ev.data.get("why", ""))], Palette.TEXT, 5.0)
			"took_up_path":
				var back: Dictionary = ev.data.get("back", {})
				hud.toast("You take up the %s.%s" % [Paths.label(defs, String(ev.data.get("path", ""))).to_lower(),
						(" " + Building.materials_words(defs, back).capitalize() + " back.") if not back.is_empty() else ""], Palette.GOOD, 3.0)
			"tale_false":   # 0.96: a tale found out (systems/tales.gd)
				hud.toast(EventText.told(ev, world, defs), Palette.TEXT, 5.0)
			"cast_awry":   # 0.50: paid for, nothing done (systems/strain.gd)
				hud.toast("The %s goes awry: the land here is worn thin by magic." % EventText.spell_label(defs, String(ev.data.get("spell", ""))).to_lower(), Palette.DANGER, 5.0)
			"tended_land":   # 0.50 (0.58: a spell now: its price said here, the cast's own toast left out)
				hud.toast("You tend the land: %s now. %s." % [Strain.of_place(world, defs, String(ev.data.get("place", ""))).word, _cap(Magic.cost_words(defs, Strain.TEND))], Palette.GOOD, 5.0)
			"enchanted":   # 0.64 (systems/enchant.gd): the working took
				hud.toast(EventText.told(ev, world, defs) + " " + _cap(Magic.cost_words(defs, String(ev.data.get("spell", "")))) + ".", Palette.GOOD, 5.0)
			"enchant_faded":   # 0.64: one of yours faded, or was undone
				hud.toast(EventText.told(ev, world, defs), Palette.TEXT, 5.0)
			"cast_stopped":   # 0.58: a channel that couldn't take at its end
				hud.toast("%s: %s" % [EventText.spell_label(defs, String(ev.data.get("spell", ""))), String(ev.data.get("why", ""))], Palette.TEXT, 5.0)
			"sowed_sward":   # 0.68 (systems/sward.gd)
				if int(ev.who[0]) == pc.id:
					hud.toast("Sown. Hay in about %d days; it spreads in the pen." % int(Sward.cfg(defs).get("days", 15)), Palette.GOOD, 3.5)
			"tended_planting":   # 0.54.1 (systems/saplings.gd)
				var pl_label := String(defs.get_def("structures", String(ev.data.get("type", ""))).get("label", "planting")).to_lower()
				var due_days := int(ev.data.get("days", 5))
				if bool(ev.data.get("drought", false)):   # 0.97 (the designer: in a drought, say so, not "sooner if a dry spell sets in")
					hud.toast("Tended. The %s needs tending again in %d day%s: there's a drought." % [pl_label, due_days, "" if due_days == 1 else "s"], Palette.GOOD, 3.5)
				else:
					hud.toast("Tended. The %s is due again in %d day%s, sooner if a dry spell sets in." % [pl_label, due_days, "" if due_days == 1 else "s"], Palette.GOOD, 3.5)
			"built":
				if ev.data.has("from") and int(ev.data.get("more", 0)) > 0:
					pass   # 0.57: a bridge's section raised, more of its span to go: told once the span is done
				elif ev.data.has("from"):   # 0.46: raised in place
					hud.toast("The %s is a %s now.%s" % [String(defs.get_def("structures", String(ev.data.from)).get("label", "building")).to_lower(), defs.get_def("structures", ev.data.type).label.to_lower(),
							_built_thanks_words(ev)], Palette.GOOD, 5.0)
				elif defs.get_def("structures", ev.data.type).has("grows"):   # 0.54: a sapling or cutting set in the ground
					hud.toast(Saplings.planted_words(world, defs, String(ev.data.type)), Palette.GOOD, 6.0)   # 1.0.1: the designer's shorter words
				else:
					hud.toast("The %s is built.%s" % [defs.get_def("structures", ev.data.type).label.to_lower(),
							_built_thanks_words(ev)], Palette.GOOD, 5.0)   # 0.46: Kindness.built_for (0.84: by your share)
			"mended":   # 0.47 (systems/wear.gd)
				if not ev.who.is_empty() and int(ev.who[0]) == pc.id:
					hud.toast("The %s is mended: %s.%s" % [String(defs.get_def("structures", String(ev.data.get("type", ""))).get("label", "building")).to_lower(),
							Wear.words(int(ev.data.get("condition", Wear.FULL))), " They think the better of you for it." if int(ev.data.get("thanked", 0)) > 0 else ""], Palette.GOOD, 5.0)
			"cleared":
				if not ev.who.is_empty() and int(ev.who[0]) == pc.id:
					hud.toast("The %s is cleared away: the ground is free to build on.%s" % [String(defs.get_def("structures", String(ev.data.get("type", ""))).get("label", "ruin")).to_lower(),
							" What was still under it lies in a pile." if int(ev.data.get("found", 0)) > 0 else ""], Palette.GOOD, 5.0)
			"fell":
				if mine:
					hud.toast(EventText.told(ev, world, defs), Palette.DANGER, 6.0)
			"sowed":  # slice 4 (a harvest shows as what was made: "+45 barley, +6 barley seed")
				var cd: Dictionary = defs.get_def("crops", String(ev.data.get("crop", "")))
				hud.toast("%s sown: ripe in about %d days if it's tended every %d." % [_cap(Farming.label(defs, String(ev.data.get("crop", "")))),
						int(cd.get("grow_days", 0)), int(cd.get("needs_tending_every_days", 0))], Palette.GOOD, 4.0)
			"field_cleared":
				hud.toast("The field is cleared.", Palette.TEXT, 3.0)
			"fed_animal":  # slice 5 (milk, eggs and a slaughter's drops show as what was made)
				hud.toast("The %s eats." % Livestock.label(defs, String(ev.data.get("animal", ""))), Palette.GOOD, 2.5)
			"tamed_animal", "tame_failed":  # 0.38
				if not ev.who.is_empty() and int(ev.who[0]) == pc.id:
					hud.toast(EventText.tame_toast(ev, defs), Palette.GOOD if ev.kind == "tamed_animal" else Palette.TEXT, 6.0 if ev.kind == "tamed_animal" else 4.0)
			"let_go_animal":  # 0.50.3: a lead that ended by itself (a let-go by hand toasts at the tap)
				if not ev.who.is_empty() and int(ev.who[0]) == pc.id and String(ev.data.get("why", "")) != "let_go":
					var an: String = Livestock.label(defs, String(ev.data.get("animal", "")))
					hud.toast({"penned": "The %s goes into the pen and settles there." % an, "too_far": "The %s slipped its rope: you got too far ahead." % an,
							"asleep": "The %s wandered off while you slept." % an, "away": "The %s is off its rope." % an}.get(String(ev.data.why), "The %s is off its rope." % an),
							Palette.GOOD if String(ev.data.why) == "penned" else Palette.TEXT, 3.0)
			"buried_plain":  # 0.69.1: a body buried where it lay, no marker
				if ev.who.size() > 1 and int(ev.who[0]) == pc.id:
					hud.toast("%s is buried. Nothing marks the place." % EventText._name(world, ev.who[1]), Palette.TEXT, 3.0)
			"buried_animal":  # 0.50.3
				if not ev.who.is_empty() and int(ev.who[0]) == pc.id:
					hud.toast("The %s is buried." % Livestock.label(defs, String(ev.data.get("animal", ""))), Palette.TEXT, 2.5)
			"searched_ruin":   # 0.34
				if not ev.who.is_empty() and int(ev.who[0]) == pc.id:
					var what := String(ev.data.get("what", ""))
					var words: String = {"nothing": "Nothing in the ruin but stones and roots.", "coin": "Old coin, green with age, under a fallen stone.",
							"gear": "Something finely made, wrapped in rotted cloth: it has kept well.", "writing": "Faded writing scratched on a stone. You can't make it out: someone who knows magic might.",
							"guardian": "Something stirs in the rubble: one of the old dead, risen. Run, or fight!",
							"plan": "A written plan, in a box that has kept it dry: %s. Read it from Do → Craft." % (Calligraphy.label(defs, String(ev.data.plan_key)).to_lower() if ev.data.has("plan_key") else String(defs.get_def("items", String(ev.data.get("item", ""))).get("label", "a plan")).to_lower())}.get(what, "")
					if what == "writing" and ev.data.has("spell") and ev.data.get("needs", []).is_empty() and ev.data.has("level"):   # 0.64: beyond your magic yet
						words = "Faded writing on a stone: %s, you think, but it is beyond your magic yet (magic %d)." % [String(defs.get_def("spells", String(ev.data.spell)).get("label", "a spell")).to_lower(), int(ev.data.level)]
					elif what == "writing" and ev.data.has("spell"):   # 0.42 (M): a site's spell, beyond you yet: what it builds on
						words = "Faded writing on a stone: %s, you think, but it builds on %s, which you don't know yet." % [String(defs.get_def("spells", String(ev.data.spell)).get("label", "a spell")).to_lower(),
								Magic.spell_labels(defs, ev.data.get("needs", []))]
					elif what == "scroll" and ev.data.has("spell"):   # 0.69.1: a spell in writing, to read (or sell)
						words = "Old writing, kept dry in a sealed jar: a scroll of %s. Read it from Do → Cast to learn it, at its price; or sell it." % String(defs.get_def("spells", String(ev.data.spell)).get("label", "a spell")).to_lower()
					elif what == "spell":
						words = "Faded writing on a stone, and you can read it: %s. It is yours, at its price: %s." % [String(defs.get_def("spells", String(ev.data.get("spell", ""))).get("label", "a spell")), Magic.learn_words(defs, String(ev.data.get("spell", "")))]
					elif what == "plan" and ev.data.has("plan"):   # 0.40: a site's own plan (the learned_plan toast follows)
						words = "The builders' marks are still there to read: how a %s was raised." % String(defs.get_def("structures", String(ev.data.plan)).get("label", "building")).to_lower()
					elif what == "goods":   # 0.40
						words = "Left behind and still good: %s." % defs.count_words(String(ev.data.get("item", "")), int(ev.data.get("qty", 1)))
					elif what == "hurt":   # 0.40
						words = "Stone gives way under you: %s. See to it soon." % String(defs.get_def("injuries", String(ev.data.get("injury", ""))).get("label", "hurt")).to_lower()
					if words != "":
						hud.toast(words, Palette.DANGER if what in ["guardian", "hurt"] else (Palette.GOOD if what in ["coin", "gear", "spell", "scroll", "plan", "goods"] else Palette.TEXT), 7.0)
			"learned_recipe":   # 0.68: a recipe or a building's plan (systems/knowledge.gd)
				if not ev.who.is_empty() and int(ev.who[0]) == pc.id:
					var lk := String(ev.data.get("key", ""))
					if lk.begins_with(Knowledge.STRUCTURE):
						hud.toast("You know how a %s is built now: it's in the Build tab." % Knowledge.label(defs, lk), Palette.GOOD, 6.0)
					else:
						hud.toast("You know how to make %s now: it's in the Craft tab." % Knowledge.thing_words(defs, lk), Palette.GOOD, 6.0)
			"omen":   # 0.76: a sign on the land, never a card (systems/omens.gd): one calm toast, a quieter line in the bell
				if not ev.who.is_empty() and int(ev.who[0]) == pc.id:
					hud.toast(AimText.omen(world, ev), Palette.CASTER, 6.0)
					hud.to_bell(AimText.omen_bell(world, defs, ev), Palette.MUTED)
			"dream":   # 0.76: on waking (the night's screen says it with the woke toast; this is any other waking)
				if not ev.who.is_empty() and int(ev.who[0]) == pc.id:
					hud.toast_after(AimText.dream(world, defs, ev), Palette.CASTER, 7.0)
			"snare_set":   # 0.96 (systems/snares.gd; 1.1: a fish trap's `trap`)
				if int(ev.who[0]) == pc.id:
					hud.toast("Fish trap set. Come back in a day or two." if String(ev.data.get("trap", "")) == Snares.FISH else "Snare set. Come back in a day or two.", Palette.GOOD, 3.0)
			"snare_collected", "snare_reset":
				if int(ev.who[0]) == pc.id:
					var got: Dictionary = ev.data.get("got", {})
					var fish := String(ev.data.get("trap", "")) == Snares.FISH
					var did := ("Took up the fish trap" if fish else "Took up the snare") if String(ev.kind) == "snare_collected" else ("Emptied it" if fish else "Set it again")
					hud.toast("%s: %s." % [did, EventText.snare_catch_words(defs, got, String(ev.data.get("was", "")), String(ev.data.get("trap", "")))], Palette.GOOD if not got.is_empty() else Palette.TEXT, 4.0)
			"snare_seen_to":   # 1.0.1: a housemate saw to the player's sprung snare on the morning round (1.1: or fish trap)
				if ev.who.size() > 1 and int(ev.who[1]) == pc.id:
					var got: Dictionary = ev.data.get("got", {})
					var by = world.entities.get(int(ev.who[0]))
					hud.toast("%s saw to your %s: %s." % [String(by.name) if by != null else "Someone at home", EventText.trap_word(ev.data), EventText.snare_catch_words(defs, got, String(ev.data.get("was", "")), String(ev.data.get("trap", ""))) + (" into the stores" if not got.is_empty() else "")], Palette.GOOD if not got.is_empty() else Palette.TEXT, 4.0)
			"tracks_found", "tracks_none":   # 1.1 (systems/tracks.gd): what the ground showed; the footprints are on the map for the hour
				if not ev.who.is_empty() and int(ev.who[0]) == pc.id:
					hud.toast(Tracks.words(defs, ev.data if String(ev.kind) == "tracks_found" else {}), Palette.GOOD if String(ev.kind) == "tracks_found" else Palette.TEXT, 5.0)
			"cache_found":   # 0.76: a hidden cache (systems/maps.gd)
				if not ev.who.is_empty() and int(ev.who[0]) == pc.id:
					hud.toast(AimText.cache(defs, ev), Palette.GOOD if int(ev.data.get("empty", 0)) == 0 else Palette.MUTED, 7.0)
			"read_map":   # 0.76
				if not ev.who.is_empty() and int(ev.who[0]) == pc.id:
					var sq := int(ev.data.get("squares", 0))
					var cn := int(ev.data.get("caches", 0))
					hud.toast(("The map shows land you hadn't seen: it's on your map now." if sq > 0 else "The map shows nothing new of the land.") + \
							(" It marks %s too." % ("a hidden cache" if cn == 1 else "%d hidden caches" % cn) if cn > 0 else ""), Palette.GOOD, 6.0)
			"goal_set":   # 0.76: beginner's luck starts: its one toast, in calm ink (the day's luck after is the Character sheet's alone)
				if not ev.who.is_empty() and int(ev.who[0]) == pc.id:
					if int(ev.data.get("tier", 1)) > 1:   # straight on along the path after reaching a step
						hud.toast_after("Next on your road: %s. %s" % [_goal_words({"id": String(ev.data.get("goal", "")), "skill": String(ev.data.get("skill", ""))}), AimText.BEGINNER], Palette.TEXT, 6.0)
					else:
						hud.toast(AimText.BEGINNER, Palette.TEXT, 5.0)
			"wrote_plan":   # 0.68: the writing came out clean (systems/calligraphy.gd)
				if not ev.who.is_empty() and int(ev.who[0]) == pc.id and Calligraphy.kind_of(String(ev.data.get("plan", ""))) == Calligraphy.MAP_KIND:
					hud.toast("A clear map of %s: it's in your pack." % Calligraphy.thing_words(defs, String(ev.data.get("plan", ""))), Palette.GOOD, 5.0)
				elif not ev.who.is_empty() and int(ev.who[0]) == pc.id:
					hud.toast(("A clear scroll of %s: it's in your pack." if Calligraphy.kind_of(String(ev.data.get("plan", ""))) == Calligraphy.SPELL else "A clear plan of a %s: it's in your pack.") % Calligraphy.thing_words(defs, String(ev.data.get("plan", ""))), Palette.GOOD, 5.0)
			"plan_ruined":   # 0.68: spoiled as it was written: you know at once
				if not ev.who.is_empty() and int(ev.who[0]) == pc.id and Calligraphy.kind_of(String(ev.data.get("plan", ""))) == Calligraphy.MAP_KIND:
					hud.toast("Spoiled: the map went wrong as you drew it. The paper and ink are lost.", Palette.DANGER, 6.0)
				elif not ev.who.is_empty() and int(ev.who[0]) == pc.id:
					hud.toast(("Spoiled: the scroll of %s went wrong as you wrote it. The paper and ink are lost." if Calligraphy.kind_of(String(ev.data.get("plan", ""))) == Calligraphy.SPELL else "Spoiled: the plan of a %s went wrong as you wrote it. The paper and ink are lost.") % Calligraphy.thing_words(defs, String(ev.data.get("plan", ""))), Palette.DANGER, 6.0)
			"hemp_rotted":   # 0.68: left too long in the water
				if not ev.who.is_empty() and int(ev.who[0]) == pc.id:
					hud.toast("Your hemp was left too long in the water: it has rotted away.", Palette.DANGER, 5.0)
			"learned_plan":   # 0.35
				if not ev.who.is_empty() and int(ev.who[0]) == pc.id:
					hud.toast("You know how a %s is built now: it's in the Build tab." % String(defs.get_def("structures", String(ev.data.get("plan", ""))).get("label", "building")).to_lower(), Palette.GOOD, 6.0)
			"nature":   # 0.54.2: a trait earned, or lost (sim/systems/nature.gd)
				if not ev.who.is_empty() and int(ev.who[0]) == pc.id:
					var nl := String(load("res://sim/systems/traits.gd").def_of(defs, String(ev.data.get("trait", ""))).get("label", "")).to_lower()
					hud.toast("You've become known as %s." % nl if int(ev.data.get("held", 0)) > 0 else "You're no longer thought %s." % nl, Palette.GOOD if int(ev.data.get("held", 0)) > 0 else Palette.MUTED, 6.0)
			"achieved":   # 0.31+: a life's aim
				if not ev.who.is_empty() and int(ev.who[0]) == pc.id:
					var gid := String(ev.data.get("goal", ""))   # 0.76: the title it brings, and where the road goes
					var ttl := Aims.title_words(defs, gid, String(ev.data.get("skill", "")))
					var after := "Choose your next purpose on the Character sheet."
					if Aims.next_of(defs, gid).size() > 1:
						after = "The road forks: choose on the Character sheet."
					elif Aims.next_of(defs, gid).size() == 1:
						after = ""
					hud.toast(("You've done it: %s." % String(defs.get_def("goals", gid).get("label", "your purpose")).to_lower()) + (" You're known as %s now." % ttl if ttl != "" else "") + (" " + after if after != "" else ""), Palette.GOOD, 7.0)
			"companion":   # 0.31
				if ev.who.size() > 1 and int(ev.who[1]) == pc.id:
					hud.toast("The %s follows you now: they keep at your heel and stand with you in a fight. Feed them each day." % String(defs.get_def("animals", String(ev.data.get("animal", ""))).get("label", "stray")).to_lower(), Palette.GOOD, 6.0)
			"companion_left":
				if ev.who.size() > 1 and int(ev.who[1]) == pc.id:
					hud.toast("Unfed, the %s has gone their own way." % String(defs.get_def("animals", String(ev.data.get("animal", ""))).get("label", "stray")).to_lower(), Palette.DANGER, 5.0)
			"bought_animal":
				var bk := String(ev.data.get("animal", ""))
				if bool(defs.get_def("animals", bk).get("livestock", {}).get("unpenned", false)) if defs.has("animals", bk) else false:   # 0.98: a cat roams, no pen, and is "they"
					hud.toast("The %s is yours. They follow you home and keep about it, no pen needed." % Livestock.label(defs, bk), Palette.GOOD, 6.0)
				else:
					hud.toast("The %s is yours. It follows you home; a pen keeps it, hay keeps it through winter." % Livestock.label(defs, bk), Palette.GOOD, 6.0)
			"reply":
				hud.toast(ev.data.text, Palette.GOOD if ev.data.kind in ["agreed", "paid"] else Palette.TEXT, 5.0)
			"learned":
				if ev.who[0] == pc.id:
					hud.toast("%s has learned %s." % [pc.name, defs.get_def("skills", ev.data.skill).label.to_lower()], Palette.GOOD, 5.0)
			"learned_spell":  # magic (slice 4)
				if ev.who[0] == pc.id:
					hud.toast("%s has learned %s. From now on, %s." % [pc.name, defs.get_def("spells", ev.data.spell).get("label", "a spell").to_lower(), Magic.learn_words(defs, String(ev.data.spell))], Palette.GOOD, 6.0)
			"cast":
				map_view.spell_burst(int(ev.who[1]) if ev.who.size() > 1 else int(ev.who[0]), String(ev.data.get("spell", "")), int(ev.who[0]), int(ev.data.get("from", -1)))   # 0.31+: every spell is seen (0.68: a bolt's flight from the caster, a drain's thread from who paid)
				var caster = world.entities.get(int(ev.who[0]))
				if caster != null and caster.pos != null and pc.pos != null and maxi(absi(caster.pos.x - pc.pos.x), absi(caster.pos.y - pc.pos.y)) <= 9:
					load("res://sim/systems/almanac.gd").note(world, ["spell:" + String(ev.data.get("spell", ""))])   # a spell seen cast goes in the almanac
				if _fight_screen(pc) and FightLog.kind(world, pc, ev) != "":   # 0.80: a spell of yours, or on you, in a fight: the log's
					var by_foe: bool = int(ev.who[0]) != pc.id and world.entities.has(int(ev.who[0])) and Combat.against(world, pc, world.entities[int(ev.who[0])])
					hud.log_fight(EventText.told(ev, world, defs), Palette.DANGER if by_foe else Palette.GOOD)
				elif ev.who[0] == pc.id and not String(ev.data.get("kind", "")) in ["combat", "enchant"] and not Strain.tends(defs, String(ev.data.get("spell", ""))) \
						and not ev.data.has("unwoven") and String(defs.get_def("spells", String(ev.data.get("spell", ""))).get("effect", {}).get("type", "")) != "unweave":   # 0.64: an unweaving's toast is `unwove`'s, an enchantment's `enchanted`; is `unwove`'s  # a bolt's toast is its hit (0.58: tending's is tended_land's)
					var price := _cap(Magic.cost_words(defs, String(ev.data.spell)))
					if ev.data.has("from") and world.entities.has(int(ev.data.from)):  # dark magic (slice 6): someone else paid
						price = "Paid by %s: %s" % [world.entities[int(ev.data.from)].name, Magic.cost_words(defs, String(ev.data.spell))]
					hud.toast("%s: %s %s." % [defs.get_def("spells", ev.data.spell).get("label", "A spell"), Magic.effect_words(defs, String(ev.data.spell)), price], Palette.GOOD, 5.0)
			"experiment_failed":  # magic2: the price without the spell
				if ev.who[0] == pc.id:
					hud.toast("%s couldn't work out %s. The price is paid all the same, for a season: %s." % [pc.name, EventText.spell_label(defs, String(ev.data.spell)).to_lower(), Magic.learn_words(defs, String(ev.data.spell)).trim_suffix(", for good")], Palette.DANGER, 6.0)
			"experiment_eased":  # 0.94: a failed attempt's price worn off, its attribute point back
				if int(ev.who[0]) == pc.id:
					hud.toast(EventText.told(ev, world, defs), Palette.GOOD, 5.0)
			"knitted", "sympathy_eased":  # magic2
				if pc.id in ev.who:
					hud.toast(EventText.told(ev, world, defs), Palette.GOOD, 5.0)
			"unwove":  # 0.64: an unweaving, yours or against you
				if pc.id in ev.who:
					var took: bool = int(ev.data.get("took", 0)) > 0
					var mine_uw: bool = int(ev.who[0]) == pc.id
					hud.toast(_unwove_words(ev), (Palette.GOOD if mine_uw else Palette.DANGER) if took else Palette.TEXT, 4.0)
			"dispelled", "laid_to_rest":  # 0.64
				if int(ev.who[0]) == pc.id or (ev.kind == "dispelled" and ev.who.size() > 1 and int(ev.who[1]) == pc.id):
					hud.toast(EventText.told(ev, world, defs), Palette.GOOD, 4.0)
			"aura_dropped":  # 0.64: let go by choice, asleep, spent or dispelled
				if int(ev.who[0]) == pc.id:
					hud.toast(EventText.told(ev, world, defs), Palette.TEXT, 4.0)
			"calmed":  # 0.42 (M): what the calming did (the cast's own toast says what it is)
				if ev.who[0] == pc.id:
					hud.toast(EventText.told(ev, world, defs), Palette.GOOD if not ev.data.get("turned", []).is_empty() or not ev.data.get("soothed", []).is_empty() or not ev.data.get("eased", []).is_empty() else Palette.TEXT, 4.0)
			"drained":  # dark magic (slice 6): the character as victim feels only the symptom, and no name
				hud.toast("You feel suddenly %s." % Dark.symptom_words(defs, String(ev.data.get("need", ""))), Palette.DANGER, 5.0)
			"witnessed_dark":  # the character saw it, or was seen
				if ev.who[0] == pc.id:
					hud.toast("You saw %s draw on %s's %s." % [world.entities[ev.who[1]].name, EventText.who_words(world, ev.data.get("victim", -1)),
							defs.get_def("needs", String(ev.data.get("need", ""))).get("label", "strength").to_lower()], Palette.DANGER, 6.0)
				else:
					hud.toast("%s saw that." % world.entities[ev.who[0]].name, Palette.DANGER, 5.0)
			"suspects":  # suspicion from patterns: the character suspects, or is suspected
				if ev.who[0] == pc.id:
					hud.toast("You suspect %s: twice now you've felt drained with them near." % world.entities[ev.who[1]].name, Palette.DANGER, 6.0)
				else:
					hud.toast("%s has grown wary of you." % world.entities[ev.who[0]].name, Palette.DANGER, 5.0)
			"kept_word":
				hud.toast("%s kept their word." % world.entities[ev.who[0]].name, Palette.GOOD, 4.0)
			"obligation_broken":
				var who_failed: String = world.entities[ev.who[0]].name
				hud.toast("%s let %s down." % [who_failed, world.entities[ev.who[1]].name if ev.who[1] != pc.id else "you"] if ev.who[0] != pc.id else "You let %s down." % world.entities[ev.who[1]].name, Palette.DANGER, 5.0)
			"partner_away":  # 0.56: gone home beyond the map, still your partner (sim/systems/settling.gd)
				var away = world.entities.get(int(ev.who[1]) if ev.who.size() > 1 else -1)
				if away != null and int(ev.who[0]) == pc.id:
					hud.toast("%s has gone home to %s, %d days' road beyond the %s gate. You are still partners, but apart %d days, a partnership fades." % [
							away.name, String(ev.data.get("home", "far away")), int(ev.data.get("days", 0)), String(ev.data.get("gate", "")),
							int(Settling._f(defs, "lapse_days"))], Palette.TEXT, 12.0)
			"partner_back":  # 0.56
				var back = world.entities.get(int(ev.who[1]) if ev.who.size() > 1 else -1)
				if back != null and int(ev.who[0]) == pc.id:
					hud.toast("%s has come back by %s from %s to see you. Ask %s to stay, if you'd have %s live with you." % [back.name, EventText._road(world, defs, String(ev.data.get("gate", ""))), String(ev.data.get("home", "far away")), back.name, back.name], Palette.GOOD, 10.0)
			"bond_cooling":  # 0.56: too long apart
				var o2: int = ev.who[1] if ev.who[0] == pc.id else ev.who[0]
				hud.toast("It's been %d days since you saw %s, and it's cooling between you. At %d days apart your partnership will fade." % [int(ev.data.get("days", 0)), world.entities[o2].name, int(ev.data.get("lapse", 0))], Palette.TEXT, 10.0)
			"bond_formed", "bond_ended":
				if ev.kind == "bond_ended" and String(ev.data.get("why", "")) in ["faded", "parted"]:
					hud.toast(EventText.told(ev, world, defs).replace(pc.name + " and ", "You and "), Palette.DANGER, 10.0)
					continue
				var o: int = ev.who[1] if ev.who[0] == pc.id else ev.who[0]
				hud.toast("%s: %s %s." % [world.entities[o].name, defs.get_def("bonds", ev.data.type).label.to_lower(), "now" if ev.kind == "bond_formed" else "no more"], Palette.TEXT, 4.0)
			"fell_ill", "recovered":   # 0.94 (the designer: "I got sick and got over it (fevered) without any notifications"): your own, every sickness
				if ev.data.has("disease") and int(ev.who[0]) == pc.id:   # (a `recovered` with no disease is strength coming back after a fight)
					hud.toast(_you(EventText.told(ev, world, defs), pc.name), Palette.DANGER if ev.kind == "fell_ill" else Palette.GOOD, 6.0)
			"break_started":
				hud.toast("%s has broken down: %s." % [pc.name if ev.who[0] == pc.id else world.entities[ev.who[0]].name, ev.data.why], Palette.DANGER, 5.0)
			"break_ended":
				hud.toast("%s is themselves again." % world.entities[ev.who[0]].name, Palette.GOOD, 4.0)
			"need_stage":
				if ev.data.worse:
					var s: Dictionary = {}
					for st in defs.get_def("needs", ev.data.need).stages:
						if st.id == ev.data.stage:
							s = st
					var sev := _severity(defs.get_def("needs", ev.data.need), s)
					hud.toast("%s is %s." % [pc.name, String(s.get("label", ev.data.stage)).to_lower()], hud.SEVERITY[sev], 4.0)
			"collapsed":
				if _fight_screen(pc):   # 0.80: in a fight, said in its log (no toasts there): they drop on the spot
					hud.log_fight("%s collapses from exhaustion and can't fight on." % pc.name, Palette.DANGER)
				else:
					hud.toast("%s collapses from exhaustion." % pc.name, Palette.DANGER, 4.0)
			"died":
				_show_death()
	for b in broke:   # 0.94: "Your snare broke. Make another to go on." after the round's catch and its "Stopped", so it is the one on top
		hud.toast("%s Make another to go on." % String(b), Palette.DANGER, 6.0)


## 0.50.3 (playtest: "getting notifications for things like maud's keep spell wearing off and
## brackenford's forge going out"; "'4 milk rotted'... definitely from another village"): the
## one rule for which world events are said aloud. About the player (in `who`), the player's
## home, a thing of theirs (`_mine_structure`), or the place they stand in; world news only
## when it is near home (a trader, a band); and what always matters (raids on home, deaths
## near, the storyteller's word, news heard aloud, the player's own petitions and offers).
## Everything else is in the log, the history and the News sheet, not toasted.
func _mine(ev: Dictionary) -> bool:
	var pc := world.pc_entity()
	var home := Places.home_id(world, pc)
	var d: Dictionary = ev.data
	var place := String(d.get("place", ""))
	var who: Array = ev.get("who", [])
	match ev.kind:
		"rotted":   # the pack, or a store at home or the one stood at
			return who.has(pc.id) or (not who.is_empty() and _mine_structure(int(who[0])))
		"fire_out":
			return not who.is_empty() and _mine_structure(int(who[0]))
		"set_alight", "fire_caught", "fire_put_out", "burned_down", "raze_begun", "razed", "salted", "rebuilt", "lantern_charged":   # 0.77: yours, home's, or in sight
			if who.has(pc.id) or (place != "" and place == home):
				return true
			var fp = d.get("pos")
			return fp is Array and pc.pos != null and maxi(absi(int(fp[0]) - pc.pos.x), absi(int(fp[1]) - pc.pos.y)) <= Burning.ALARM_WITHIN
		"born":   # 0.84: a child at home (one of yours has the birth card instead)
			return place != "" and place == home and not who.has(pc.id)
		"passing_through", "settled", "joined", "theft_found", "poison_found":   # home, or where they stand
			return who.has(pc.id) or _my_place(place)
		"asked_share", "turned_out", "cat_came", "livestock_soured", "fell", "outbreak_over", "told_to_leave", "driven_out", "set_upon":   # the household's own
			return who.has(pc.id) or (place != "" and place == home and ev.kind != "caravan_dealt") or int(d.get("by", -1)) == pc.id
		"paid_off", "paid_tribute", "plea_given", "took_in", "turned_away", "gift_came":
			return who.has(pc.id) or place == "" or place == home
		"moved":
			return String(d.get("to", "")) == home or String(d.get("from", "")) == home
		"exodus":   # 0.52: from the player's home (or, one day, to it); never another village's
			return home != "" and (place == home or String(d.get("to", "")) == home)
		"raided":   # (0.50: a band told of has no one to name)
			return String(d.get("from", "")) == home or (not who.is_empty() and world.entities.has(int(who[0])) and world.entities[int(who[0])].tier == 1)
		"clash", "help_asked", "help_sent", "decided", "grudge_formed", "grudge_ended", "went_after", "brawl", "made_peace", "new_head", "chased_off", "sally", "sally_over":
			return place == home or String(d.get("to", "")) == home or who.has(pc.id)
		"defend_called", "defend_answered", "defend_there", "defend_kept", "defend_failed", "defend_stood":   # 0.69: home called on, or home calling
			return who.has(pc.id) or (home != "" and (String(d.get("p", "")) == home or String(d.get("d", "")) == home))
		"trip_out", "trip_there", "trip_over", "trip_left", "stand_in", "stand_in_over", "caravan_dealt", "caravan_abroad", "caravan_back", "seek_on":   # 0.67: your band, or home's
			return who.has(pc.id) or (place != "" and place == home and ev.kind != "caravan_dealt") or int(d.get("by", -1)) == pc.id
		"band_grumbled", "band_challenged", "patrol_sent":   # 0.92: the player's band for good
			var bg = Groups.group_of(world, pc)
			return who.has(pc.id) or (bg != null and String(d.get("name", "")) == bg.name)
		"overthrown", "new_leader", "left_group", "expelled", "joined_group":   # the player's own group
			var g = Groups.group_of(world, pc)
			return who.has(pc.id) or (g != null and (int(d.get("group", -1)) == g.id or String(d.get("name", "")) == g.name))
		"pact_made", "pact_ended", "word_broken", "word_kept", "tithe_paid", "tithe_missed", "grateful":   # 0.69: a pact of home's
			return home != "" and home in [String(d.get("a", "")), String(d.get("b", "")), String(d.get("from", "")), String(d.get("to", "")), String(d.get("by", "")), place]
		"border_near", "let_be", "eat_chosen", "rebelled", "rebellion_over", "absorbed", "left_quarter", "stayed_quarter", "broke_away", "border_grew":   # 0.78: home's border, or one round home
			return home != "" and home in [place, String(d.get("by", "")), String(d.get("against", "")), String(d.get("into", "")), String(d.get("from", "")), String(d.get("to", ""))]
		"band_formed", "disbanded":   # a band near home, or near the player
			var band = world.entities.get(int(d.get("group", who[0] if not who.is_empty() else -1)))
			return band != null and band.pos != null and _near_home(band.pos)
		"band_demand", "band_recruited", "band_stays":   # 0.77: home asked, or home's own gone over
			return place != "" and place == home
		"band_split":   # 0.77: a band near home splitting
			var band = world.entities.get(int(who[2]) if who.size() > 2 else -1)
			return band != null and band.pos != null and _near_home(band.pos)
		"trader_came":   # on the road in by a gate near home (News.trader_near's rule)
			return _near_home(world.map.gate_pos(String(d.get("gate", ""))))
		"round_called", "round_set", "round_dealt", "round_back":   # 0.85: a village's trader at home, or one of home's
			return home != "" and (String(d.get("to", "")) == home or String(d.get("from", "")) == home)
		"trader_at":
			var trader = world.entities.get(int(who[0])) if not who.is_empty() else null
			return place == home or (trader != null and trader.tier == 1)
		"crop_ripe", "crop_failed", "blighted":   # the fields at home, or in sight
			var f = Farming.field_by_id(world, int(d.get("field", -1)))
			return f != null and Farming.concerns(world, pc, f)
		"born_animal", "strayed", "livestock_killed", "livestock_starved":   # the herd at home, or where they stand
			return _my_place(place)
		"restless_dead":   # the dead walking near, at home, or killing
			return bool(d.get("risen", false)) or place == home or not d.get("killed", []).is_empty()
		"planting_grew", "planting_died", "browser_came":   # 0.54: one the player planted, or one about home (0.94: a rabbit or deer come to eat one)
			if int(d.get("by", -1)) == pc.id:
				return true
			var reach := _home_reach(pc)
			return reach.size != Vector2i.ZERO and reach.has_point(Vector2i(int(d.get("x", -1)), int(d.get("y", -1))))
	return true


## The player's home, or the place they stand in.
func _my_place(place: String) -> bool:
	if place == "":
		return false
	var pc := world.pc_entity()
	return place == Places.home_id(world, pc) or (pc.pos != null and Places.area(world, place).has_point(pc.pos))


## Within twice News.NEAR_HOME of home (or, homeless, of the player), or of the player.
func _near_home(at: Vector2i) -> bool:
	if at.x < 0:
		return false
	var pc := world.pc_entity()
	var near: int = News.NEAR_HOME * 2
	var h: Vector2i = News._home_spot(world, pc)
	if h.x >= 0 and absi(at.x - h.x) <= near and absi(at.y - h.y) <= near:
		return true
	return pc.pos != null and absi(at.x - pc.pos.x) <= near and absi(at.y - pc.pos.y) <= near


## A structure that is the player's to hear of: one at home (its reach, as the away card's), the
## store they stand at, or one they built, fed or kept this session (`_my_things`).
var _my_things := {}   # structure id -> true (view only: a reload forgets the ones away from home)

func _mine_structure(sid: int) -> bool:
	if _my_things.has(sid):
		return true
	var pc := world.pc_entity()
	var st = null
	for x in world.structures:
		if int(x.id) == sid:
			st = x
			break
	if st == null:
		return false
	var home := _home_reach(pc)
	if home.size != Vector2i.ZERO and home.has_point(Vector2i(int(st.pos[0]), int(st.pos[1]))):
		return true
	var here = Commands.store_near(world, defs, pc.pos) if pc.pos != null else null
	return here != null and int(here.id) == sid


## What the player builds, feeds and keeps is theirs to hear of wherever it stands.
func _note_mine(ev: Dictionary) -> void:
	var who: Array = ev.get("who", [])
	if who.is_empty() or int(who[0]) != world.pc:
		return
	match ev.kind:
		"built":
			_my_things[int(ev.data.get("structure", -1))] = true
		"fed_fire":
			_my_things[int(ev.data.get("fire", -1))] = true
		"cast":
			var sp := String(ev.data.get("spell", ""))
			var pc := world.pc_entity()
			if defs.has("spells", sp) and String(defs.get_def("spells", sp).get("effect", {}).get("type", "")) == "keep" and pc.pos != null:
				var st = Commands.store_near(world, defs, pc.pos)
				if st != null:
					_my_things[int(st.id)] = true


## The herd's news (slice 5): a birth, a stray, a kill, a starvation, for the animals of
## the character's own place, or of a place they are standing in.
func _announce_livestock(ev: Dictionary) -> void:
	var pc := world.pc_entity()
	var place := String(ev.data.get("place", ""))
	if place == "" or (place != Places.home_id(world, pc) and not Places.area(world, place).has_point(pc.pos)):
		return
	hud.toast(EventText.told(ev, world, defs), Palette.GOOD if ev.kind == "born_animal" else Palette.DANGER, 5.0)


## A crop ripening or failing (slice 4), for the fields at home or within sight.
func _announce_crop(ev: Dictionary) -> void:
	var f = Farming.field_by_id(world, int(ev.data.get("field", -1)))
	if f == null or not Farming.concerns(world, world.pc_entity(), f):
		return
	var name := Farming.label(defs, String(ev.data.get("crop", "")))
	if ev.kind == "blighted":   # 0.50 (systems/blight.gd)
		hud.toast("Blight in the %s: tend it daily to pull the sick plants." % name, Palette.DANGER, 5.0)
	elif ev.kind == "crop_ripe":
		hud.toast("The %s %s ripe." % [name, Farming.is_are(defs, String(ev.data.get("crop", "")))], Palette.GOOD, 4.0)
	else:
		var why := String(ev.data.get("why", ""))
		hud.toast(("Frost has killed the %s." if why == "frost" else ("Blight has taken the %s." if why == "blight" else "The %s has rotted in the field.")) % name, Palette.DANGER, 5.0)


## Combat events (slice 3) as toasts, when the character is in them or they're in sight;
## a hit flashes the sprite that took it. True when the event was a combat one.
var _got_away_at := -1   # 0.61: when the player's quarry last got away (its fight's end says nothing more)

func _announce_combat(ev: Dictionary) -> bool:
	if not ev.kind in COMBAT_EVENTS:
		return false
	var pc := world.pc_entity()
	var d: Dictionary = ev.data
	var who: Array = ev.get("who", [])
	var actor: int = int(who[0]) if not who.is_empty() else -1
	var target: int = int(d.get("target", -1))
	var about := [actor, target, int(d.get("victim", -1)), int(d.get("for", -1)), int(d.get("by", -1))]
	for id in who:
		about.append(int(id))
	if ev.kind == "attacked" and not bool(d.get("missed", false)):   # (0.54.2: a miss doesn't shake them)
		map_view.flash(target)
	var mine: bool = about.has(pc.id)
	var a = world.entities.get(actor)
	var in_sight: bool = a != null and a.pos != null and pc.pos != null and (Vector2(a.pos) - Vector2(pc.pos)).length() <= 12.0
	if not mine and not in_sight:
		return true
	if ev.kind == "got_away":   # 0.61 (playtest: the hunt ended with no word when the rabbit ran off)
		_got_away_at = world.time
		if _fight_screen(pc):
			if FightLog.kind(world, pc, ev) != "":
				hud.log_fight(EventText.told(ev, world, defs), Palette.TEXT)
		else:
			hud.toast(EventText.told(ev, world, defs), Palette.TEXT, 3.5)
		return true
	if ev.kind == "fight_over" and actor == pc.id and _got_away_at == world.time:
		return true   # (the quarry's escape said it: "your fight was over" would put it away)
	var logging := _fight_screen(pc)   # 0.80: on the fight's screen it is the log's, not a toast, or nothing
	if logging and FightLog.kind(world, pc, ev) == "":
		return true
	var colour := Palette.TEXT
	match ev.kind:
		"attacked":
			colour = Palette.DANGER if target == pc.id else Palette.TEXT
		"injured", "morale_broke", "charged":
			colour = Palette.DANGER if mine else Palette.TEXT
		"killed":
			var v = world.entities.get(int(d.get("victim", -1)))
			colour = Palette.DANGER if (v != null and v.kind == "person") else Palette.GOOD
		"fled", "fight_over", "took_up", "gave_ground", "held_back", "roused":
			colour = Palette.TEXT
		"rallied":
			colour = Palette.GOOD
		"ally_joined", "treated", "injury_healed", "hunted", "covered":
			colour = Palette.GOOD
	if ev.kind == "attacked" and bool(d.get("missed", false)):
		colour = Palette.TEXT   # (a miss at you harms nothing)
	if logging:
		hud.log_fight(EventText.told(ev, world, defs), colour)
	elif ev.kind == "hunted":
		hud.toast_after(EventText.told(ev, world, defs), colour, 3.5)   # 0.67.1: under "<the beast> slain by <you>", not over it
	else:
		hud.toast(EventText.told(ev, world, defs), colour, 3.5)
	return true


## 0.80 (designer: "drop on the spot"): the player collapsed with a fight on (theirs, or their side's in
## sight): the night waits. The fight's screen stays, the fight runs on by itself at its pace with the
## player lying in it taking no turns (Combat._down_round), and the warning line says so; once the
## fight is over the night comes as for any collapse.
func _down_in_fight(pc) -> bool:
	return pc.action != null and pc.action.type == "sleep" and bool(pc.action.get("forced", false)) and _fight_near(pc)


## 0.80: the fight's screen is up (or the player is in a fight it is about to show): fight events
## go to its log (view/fight_log.gd), not to toasts.
func _fight_screen(pc) -> bool:
	return hud.in_fight_mode() or (pc.alive and Combat.in_combat(world, pc))


func _show_death() -> void:
	if _in_arena() or _in_dream():   # 0.66: falling in the Arena is the bout's (it runs on without you), never a death (0.84: nor in a dream)
		return
	var pc := world.pc_entity()
	_stop_time()
	if is_instance_valid(_life_pages) or _cross.has("new"):
		return
	if not pc.ai.has(MOURNED):
		_open_life_pages(pc)   # 0.94: the life looked back on, then the closing card, then the title
		return
	_show_death_panel()
	if not (sheet.visible and sheet._name == BEGIN_TITLE):
		_begin_due = true   # (after the title, if it is up: `_process`)


## The death panel: the death in words, a button for each heir, Begin again and Menu. 0.94: what
## stays up behind (and after) the Begin again sheet once the life has been looked back on.
func _show_death_panel() -> void:
	var pc := world.pc_entity()
	var cal: Dictionary = defs.config.calendar
	var heirs := Succession.heirs(world, defs)
	var tail: String
	var line := _line_name()   # 0.51: the village the line calls home, whichever it is
	if heirs.is_empty():
		tail = "No one can take on what %s left. A new character can arrive and start again." % pc.name
	else:
		tail = "%s goes on. Who takes it on?" % _cap(line)
	hud.show_death("%s has died.\n\n%s\n%s, at %d.\n\n%s" % [
		pc.name, EventText.death_cause(pc.cause, defs, EventText.obituary_of(world, pc.id)), Clock.describe(pc.died, cal), (pc.died - pc.born) / Clock.year_seconds(cal), tail],
		heirs.map(func(h): return [h.id, h.name]))


# --- 0.94: the death flow, and beginning again ----------------------------------------------------
# The designer: "something that walks through the character's history etc, and then something that
# says 'the village will outlive you, make a new char' and sends you back to the main menu", and "I
# don't currently have the option of starting on a new map". The character dies: after a moment the
# life pages (view/life_pages.gd) come up over the darkened map, a page a tap, ending on the closing
# card; the dead character is marked `ai.mourned` (so a reload goes on from the title, not the pages
# again) and the title comes back. Past it, Begin again: carry on as an heir (as before), or a
# newcomer, named (any naming culture's suggestion, tap for another, or typed), who arrives in a
# village here (the 0.70 picker) or on a land the line has never lived on (sim/systems/new_land.gd,
# on the crossing's worker and screen). The death panel stays behind it as before. The designer,
# 2026-12-19: "When I created Yara I picked name, appearance, race etc - that doesn't seem to be
# possible anymore": the newcomer is made on the first character's own pages (the new-world screen
# in character mode: name with the cultures' suggestions, people, looks, aim), creation first, the
# heirs ("take up a villager's life") after it.
const MOURNED := "mourned"
const BEGIN_TITLE := "Begin again"
var _life_pages = null
var _begin_due := false
var _begin_pc := {}   # the character made on the creation pages ({name, people, colour, hair, skin, aim?}), until they arrive
var _creating: NewWorldScreen = null


func _open_life_pages(pc) -> void:
	hud._death.hide()
	hud.hold_button.disabled = true   # (as the death panel had it: nothing runs time for the dead)
	if sheet.visible:
		sheet.close()
	var layer := CanvasLayer.new()
	layer.layer = 15   # over the map, the HUD and its toasts; under a title or a new world
	add_child(layer)
	_life_pages = LifePages.new()
	layer.add_child(_life_pages)
	_life_pages.open(world, defs, int(pc.id))
	_life_pages.finished.connect(func(): _life_looked_back(layer))


## The closing card tapped: marked, saved, and back to the title.
func _life_looked_back(layer: CanvasLayer) -> void:
	_life_pages = null
	get_tree().create_timer(0.5).timeout.connect(layer.queue_free)
	var pc := world.pc_entity()
	if not pc.alive and not pc.ai.has(MOURNED):
		pc.ai[MOURNED] = 1
		dirty = true
		_save_now()
	_show_title_again()


func _show_title_again() -> void:
	var layer := CanvasLayer.new()
	layer.layer = 25   # over everything of the game's
	add_child(layer)
	title = TitleScreen.new()
	layer.add_child(title)
	title.dismissed.connect(func():
		layer.queue_free()
		_begin_due = true)


## Begin again: make a new character (first: the same pages the first character was made on), or,
## when the player is dead, take up the life of someone who could carry on (an heir, as before).
## Modal: Menu (dead; the death panel stays behind) or Not now.
func _open_begin_again() -> void:
	_begin_due = false
	if world == null or _in_arena() or _in_dream() or not _cross.is_empty():
		return
	_stop_time()
	var pc := world.pc_entity()
	if not pc.alive:
		_show_death_panel()
		hud._death.hide()
	sheet.open(BEGIN_TITLE)
	sheet.note(("%s is gone. Who goes on?" % pc.name) if not pc.alive else ("A newcomer arrives and you play as them from now on. %s stays on, living their own life." % pc.name), Palette.MUTED)
	sheet.action("Make a new character", "", true, func(): _open_creation(), "Name, people, looks, and what they live for, as your first character was made; then where they begin: a village of this land, or a new land.", Pictures.stat("newcomer"))
	if not pc.alive:
		var heirs := Succession.heirs(world, defs)
		if not heirs.is_empty():
			sheet.heading("Or take up a villager's life")
			for h in heirs:
				var hid := int(h.id)
				var home := Places.home_id(world, h)
				var age: int = (world.time - h.born) / Clock.year_seconds(defs.config.calendar)
				sheet.compact({"icon": Pictures.figure(world, defs, h), "words": String(h.name),
					"chips": [{"id": "newcomer", "text": str(age)}], "gist": Places.label(world, home) if home != "" else "",
					"title": String(h.name), "more": "%s takes up where %s left off: all they are and know, and their place." % [h.name, pc.name],
					"act": func():
						sheet.close()
						_on_succeed(hid)})
	if trial:   # 0.98 (npe_switch): a trial's death (or a new character) can go back to the real world
		sheet.action(BACK_WORDS, "This trial is put aside with its logs, and your own world opens as you left it.", true, func():
			sheet.close()
			_switch_trial("back"), "", Pictures.stat("realm"))
	if pc.alive:
		sheet.back_to("Not now", func(): sheet.close(), false)
	else:
		sheet.back_to("Menu", func():
			sheet.close()
			_show_death_panel()
			_open_menu(), false)
	sheet.fit(0.86)


## The creation pages (view/new_world_screen.gd in character mode) over everything; Back from the
## first page comes back here.
func _open_creation(kept := {}) -> void:
	sheet.close()
	var layer := CanvasLayer.new()
	layer.layer = 20
	add_child(layer)
	var taken := []
	for e in world.living_people():
		taken.append(String(e.name).to_lower())
	_creating = NewWorldScreen.new()
	layer.add_child(_creating)
	# 1.2.1 (new_land_world_grid): where they begin is the pages' first, on the world grid
	_creating.build(_insets, defs, true, true, taken, world if Atlas.on(world) else null, kept)
	_creating.begun.connect(func(o: Dictionary):
		_begin_pc = (o.get("pc", {}) as Dictionary).duplicate(true)
		_begin_choice = _creating.choice.duplicate(true)
		var cell := String(_begin_pc.get("cell", world.cell))
		var at := String(_begin_pc.get("start_place", ""))
		_begin_pc.erase("cell")
		_begin_pc.erase("start_place")
		_close_creation()
		if not Atlas.on(world):   # (a world of one land: no grid page; its villages to pick from, as before)
			_open_start_picker("Where do you start?", "%s arrives as a newcomer, one of its people with a bed (or a tent of their own)." % String(_begin_pc.get("name", "")),
				func(place: String): _new_character(place, _begin_pc), false, _open_begin_again)
		elif cell == String(world.cell):
			_new_character(at, _begin_pc)
		else:
			_land_want = at.trim_prefix("name:")
			_start_new_land(cell, _begin_pc))
	_creating.cancelled.connect(func():
		_close_creation()
		_open_begin_again())


func _close_creation() -> void:
	if _creating != null:
		var layer := _creating.get_parent()
		var tw := create_tween()
		tw.tween_property(_creating, "modulate:a", 0.0, 0.2)
		tw.tween_callback(layer.queue_free)
		_creating = null


var _begin_choice := {}   # 1.2.1: the creation pages as they were left (Back from a new land's picker)
var _land_want := ""      # 1.2.1: the village picked on the where page, settled once the land is made (by name)


## The newcomer begins on land `k`: on the crossing's worker and screen (`_cross` with `new`).
func _start_new_land(k: String, made: Dictionary) -> void:
	var nm := String(made.get("name", ""))
	_finish_step()
	_stop_time()
	sheet.close()
	hud._death.hide()
	minimap.hide()
	_save_now()   # (the land as it stands: killed half way, the game comes back here, the dead still dead)
	store.flush()
	var land := Atlas.map_name(world.atlas, k)
	crossing_screen.grid.defs = defs   # 1.2 (crossing_map_terrain): the lands been to drawn in their ground, as on the minimap
	crossing_screen.begin(world.atlas, String(world.cell), k, Atlas.home_key(world), "", true, 0, Atlas.lived_words(defs))
	crossing_screen._head.text = "A new life in %s" % land
	if Atlas.built(world.atlas, k):   # 1.2.1: a land the line has made, woken as a crossing wakes it
		crossing_screen._note.text = "%s comes to %s as a stranger. The land is caught up to now first. The land you leave stays just as it is until one of yours comes back." % [nm, land]
	else:
		crossing_screen._note.text = "%s has never been this way: the land is being made, and its %s lived, so it has fields, graves, and stories of its own. Once only. The land you leave stays just as it is until one of yours comes back." % [nm, Atlas.lived_words(defs)]
	map_view.visible = false
	map_view.process_mode = Node.PROCESS_MODE_DISABLED
	_cross_said = ["freeze", 0, 1]
	_cross_result = {}
	_cross = {"dir": Vector2i.ZERO, "from": String(world.cell), "to": k, "new": nm}
	_cross.task = WorkerThreadPool.add_task(_new_land_work.bind(k, made.duplicate(true), world), false, "begin on a new land")


func _new_land_work(k: String, made: Dictionary, w) -> void:
	var r := NewLand.begin(store, w, defs, k, String(made.get("name", "")), version, func(stage: String, done: int, total: int):
		_cross_lock.lock()
		_cross_said = [stage, done, total]
		_cross_lock.unlock(), func(lw, d): return LandsDigest.make(lw, d), made)
	_cross_lock.lock()
	_cross_result = r
	_cross_lock.unlock()


## 0.94 (the designer, 2026-12-19: "Beginning on a new land gets the same village picker as here,
## listing the new land's villages. No auto-pick"): the new land made (`NewLand.begin`, on the
## worker), the 0.70 picker lists its villages over the crossing picture. Nothing is saved until one is
## picked (`_cross` still holds the world: no step, no save); Back (or the game closed) leaves the
## land as it was saved before beginning, read back, and the lands to choose from again.
func _open_new_land_picker() -> void:
	var r: Dictionary = _cross.pick
	var land := Atlas.map_name(r.world.atlas, String(_cross.to))
	# 1.2.1 (new_land_world_grid): the village picked on the where page, if it stands and may be
	# started in; else (gone since, or never made) this picker, as before
	var want := _land_want.to_lower()
	_land_want = ""
	if want != "":
		for pid in Newcomer.start_places(r.world, defs):
			if Villages.name_of(r.world, String(pid)).to_lower() == want:
				_settle_new_land(String(pid))
				return
	crossing_screen._head.text = "A new life in %s" % land
	_open_start_picker("Where in %s" % land, "Pick the village %s begins in: they arrive as a newcomer, with a bed if one is free. Hold a village for its card." % String(_cross.new),
		_settle_new_land, false, _new_land_back, r.world)


## A village of the new land picked: settled there, the new land is live and saved (the commit).
func _settle_new_land(place: String) -> void:
	var r: Dictionary = _cross.pick
	var why := NewLand.settle(r.world, defs, r.pending, place)
	if why != "":
		hud.toast(why, Palette.TEXT, 4.0)
		_open_new_land_picker.call_deferred()
		return
	var to := String(_cross.to)
	_cross = {}
	map_view.process_mode = Node.PROCESS_MODE_INHERIT
	map_view.visible = true
	_replace_world(r.world)
	_save_now()
	_begin_pc = {}
	crossing_screen.hide()
	_new_land_done(r, to)


## Back from the new land's villages: nothing was saved, so the land is read back as it was before
## beginning (the new land not made after all), and the lands are offered again.
func _new_land_back() -> void:
	_cross = {}
	sheet.close()
	map_view.process_mode = Node.PROCESS_MODE_INHERIT
	map_view.visible = true
	crossing_screen.hide()
	var back := store.load_world(defs)
	if back.world != null:
		_replace_world(back.world)
	_begin_due = false   # (the dead player read back would ask for Begin again: the lands are next)
	if world.pc_entity().alive:
		hud._death.hide()
	_open_creation(_begin_choice)   # 1.2.1: back to the pages, as they were left


## A new land begun (from `_settle_new_land`): the toast, and "Dream first?" as for any newcomer. On an
## error the land is read back as it was saved before (its player changed on the way).
func _new_land_done(r: Dictionary, to: String) -> void:
	if r.get("world") == null:
		var back := store.load_world(defs)
		if back.world != null:
			_replace_world(back.world)
		hud.toast("You can't begin there: %s." % String(r.get("error", "")), Palette.TEXT, 5.0)
		return
	var pc := world.pc_entity()
	if not pc.ai.has(Apprentice.KEY):   # 0.99: a new character on a new land chooses theirs too
		Apprentice.mark_due(pc)
		dirty = true
		_save_now()
	var home := Places.home_id(world, pc)
	hud.toast("%s comes into %s%s." % [pc.name, Atlas.map_name(world.atlas, to), (", to %s" % Places.label(world, home)) if home != "" else ""], Palette.HEARTH, 6.0)
	_dream().offer()


## 0.29 (playtest: the engine's own dialogs were black, with black text): a yes-or-no asked
## on the sheet like everything else. "Not now" first, so a stray tap changes nothing.
func _confirm(title: String, text: String, yes: String, on_yes: Callable) -> void:
	sheet.open(title)
	sheet.note(text, Palette.TEXT)
	sheet.action("Not now", "Nothing changes.", true, func(): sheet.close())
	sheet.action(yes, "", true, func():
		sheet.close()
		on_yes.call())
	sheet.fit()


## A new playthrough: the new character chooses the village they start in (0.70), and the old
## character stays on.
func _confirm_new_character() -> void:
	_stop_time()
	if _in_arena() or _in_dream():
		return
	menu.hide()
	_open_begin_again()   # 0.94: named, and here or on a new land


## 0.70 (the designer: a new character "picks the village they start in ... a short card each
## (people, food, bent, dangers); arrive as a newcomer with a bed"): a row a village
## (StartCards), the line's own first: [hut] the name, then people, days of food a head, and a bed
## (or the tent they bring); under it its ways and, in red, its dangers. Held, the whole card.
## `can_cancel` adds "Not now".
func _open_start_picker(title: String, words: String, on_pick: Callable, can_cancel: bool, on_back := Callable(), w = null) -> void:
	sheet.open(title)
	sheet.note(words, Palette.MUTED)
	for c in StartCards.cards(w if w != null else world, defs):   # (0.94: a new land's, not yet live)
		sheet.compact(_start_row(c, on_pick))
	if can_cancel:
		sheet.action("Not now", "Nothing changes.", true, func(): sheet.close())
	if on_back.is_valid():   # 0.94: back to Begin again
		sheet.back_to("Back", on_back, false)
	sheet.fit(0.86)


## One village's row on the picker (and its held card).
func _start_row(c: Dictionary, on_pick: Callable) -> Dictionary:
	var chips := [{"id": "belonging", "text": str(int(c.n))}]
	if int(c.days) >= 0:
		chips.append({"id": "food", "text": "%dd" % mini(999, int(c.days)), "tone": "bad" if "food short" in c.dangers else ""})
	if String(c.bed) == "tent":
		chips.append({"icon": Pictures.of(defs, "item:tent"), "text": "tent"})
	elif String(c.bed) == "bed":
		chips.append({"id": "rest", "text": "bed"})
	var gist := String(c.bent) if String(c.bent) != "" else ("nobody lives here" if bool(c.empty) else ", ".join((c.names as Array).slice(0, 3)))
	if not (c.dangers as Array).is_empty():
		gist = ", ".join(c.dangers) if gist == "" else "%s · %s" % [gist, ", ".join(c.dangers)]
	var card := PackedStringArray()
	if bool(c.empty):
		card.append("Nobody lives here: it is yours to settle.")
	else:
		var more := int(c.n) - (c.names as Array).size()
		card.append("%s%s." % [", ".join(c.names), (" and %d more" % more) if more > 0 else ""])
		var kinds := PackedStringArray()
		for k in c.folk:
			kinds.append("%d %s" % [int(c.folk[k]), String(defs.get_def("peoples", k).get("label", k)).to_lower()] if defs.has("peoples", k) else "%d" % int(c.folk[k]))
		if (c.folk as Dictionary).size() > 1:
			card.append("Folk: " + Words.and_list(kinds) + ".")
		card.append("Couples: %d." % int(c.couples))
		card.append("Food: about %d days a head in its stores." % int(c.days))
	card.append("Their ways: %s." % (String(c.bent) if String(c.bent) != "" else "no one way of life above the rest"))
	card.append("Dangers: %s." % (Words.and_list(c.dangers) if not (c.dangers as Array).is_empty() else "none known"))
	card.append("You'd have a bed there." if String(c.bed) == "bed" else ("No bed free: you'd bring a tent." if String(c.bed) == "tent" else "No bed free."))
	if bool(c.home):
		card.append("Your line's village.")
	var place := String(c.id)
	return {"icon": Pictures.of(defs, "structure:hut"), "words": String(c.name), "chips": chips, "gist": gist,
		"gist_colour": Palette.DANGER if not (c.dangers as Array).is_empty() else Palette.MUTED, "more": "\n".join(card), "title": String(c.name),
		"act": func():
			if sheet.visible:   # (0.94: put away first: what the pick opens, "Dream first?", stays up)
				sheet.close()
			on_pick.call(place)}


func _new_character(place := "", made := {}) -> void:
	menu.hide()
	var old_name := world.pc_entity().name
	var cmd := {"type": "new_character", "place": place} if place != "" else {"type": "new_character"}
	if not made.is_empty():
		cmd["name"] = String(made.get("name", ""))   # 0.94: as the player made them
		cmd["pc"] = made.duplicate(true)
	var err := _apply(cmd)
	if err != "":
		hud.toast(err, Palette.TEXT)
		return
	Apprentice.mark_due(world.pc_entity())   # 0.99: chosen after the dream's offer
	dirty = true
	_save_now()
	_replace_world(world)
	hud.toast("%s arrives at %s. %s" % [world.pc_entity().name, _line_name(), ("%s goes on without you." % old_name) if world.entities[world.lineage[-2].id].alive else ""], Palette.HEARTH, 6.0)
	_begin_pc = {}
	_dream().offer()   # 0.84 (dream): "Dream first?" for the newcomer too




## An heir takes over: the same world, seen through a different character.
func _on_succeed(heir_id: int) -> void:
	if _in_arena():
		return
	var err := _apply({"type": "succeed", "heir": heir_id})
	if err != "":
		hud.toast(err, Palette.TEXT)
		return
	dirty = true
	_save_now()
	_replace_world(world)
	hud.toast("%s takes up where %s left off, at %s." % [world.pc_entity().name, world.entities[world.lineage[-2].id].name if world.lineage.size() > 1 else "the last", _line_name()], Palette.HEARTH, 5.0)


## 0.51: the name of the village the player lives in, capitalised ("" with no home of a map
## place: a band's camp, or none).
func _home_name() -> String:
	var h := Places.home_id(world, world.pc_entity())
	return _cap(Villages.name_of(world, h)) if world.place_ids.has(h) else ""


## 0.51: the village the player's line calls home, mid-sentence ("Ashford", "the hermitage"):
## the player's own, else an earlier character's, else the first place.
func _line_name() -> String:
	var n := Villages.name_of(world, Villages.line_home(world))
	if n == "":
		return "home"
	return ("the" + n.substr(3)) if n.begins_with("The ") else n


## The weather line under the date: "−2°C · Snowstorm · Isolation · forest". 0.34: the temperature
## first, so a long line clips the place, not it (0.99.1: "Drenched" is on the status row now).
func weather_line() -> String:
	var t := world.time
	var sky := Weather.words(world, defs)
	return "%d°C%s · %s" % [roundi(Weather.air_temp(world, defs, t)), (" · " + sky) if sky != "" else "", _where()]


## 1.2 (status_full_text; the designer: the line is cut off by the clock, "Isolation · for…", with no
## way to read the rest): the weather line and every status after it, whole, for the top of the sheet
## a tap on the line opens (The year). The HUD clips both; this never does.
func full_status_line() -> String:
	var bits := PackedStringArray([weather_line()])
	var pc := world.pc_entity()
	if pc != null and pc.alive:
		for st in statuses(pc):
			bits.append(String(st[0]))
	return " · ".join(bits)


func _where() -> String:
	var pc := world.pc_entity()
	var place: Dictionary = world.map.place_at(pc.pos)
	var ground: String = defs.get_def("terrain", world.map.terrain_at(pc.pos)).label
	return ground if place.is_empty() else "%s · %s" % [place.label, ground.to_lower()]


## 0.65 (playtest): "30min", "1hr", "1hr 30min", "2 days" (it was "1 h 00 min"): view/rows.gd.
static func _duration(minutes: int) -> String:
	return Rows.duration(minutes)


## Top and bottom insets (camera cut-out, gesture bar) in viewport units.
func _safe_insets() -> Vector2:
	var screen := DisplayServer.screen_get_size()
	var safe := DisplayServer.get_display_safe_area()
	if screen.x <= 0 or safe.size.x <= 0:
		return Vector2.ZERO
	var k := get_viewport().get_visible_rect().size.x / float(screen.x)
	return Vector2(safe.position.y * k, maxf(0.0, (screen.y - safe.end.y) * k))


# --- input ---------------------------------------------------------------------------

func _on_map_tapped(tile: Vector2i) -> void:
	if _sleeping:
		return
	if _in_arena() and map_view.panned and world.pc_entity().pos == tile:
		map_view.centre()   # 0.67.1: a tap on yourself frames the fight again
		return
	if _moving_ground != "":
		_ground_tapped(tile)   # 0.96: the burial ground being moved, the same two taps
		return
	if _placing != "":
		# 0.24 (playtest): the first tap shows it there; tap elsewhere and it moves; tap it
		# again and it's planned. Nothing is placed by one stray tap.
		var type := _placing
		var d: Dictionary = defs.get_def("structures", type)
		var on_it: bool = _place_at.x >= 0 and Rect2i(_place_at, Vector2i(d.footprint[0], d.footprint[1])).has_point(tile)
		var span: Dictionary = Bridges.span(world, defs, type, _place_at, world.pc_entity().pos) if d.has("bridge") and _place_at.x >= 0 else {}
		if span.has("tiles") and tile in span.tiles:
			on_it = true   # 0.44: anywhere on the span shown
		if not on_it:
			_place_at = tile
			var problem := Building.placement_problem(world, defs, type, tile)
			map_view.set_ghost(type, tile, problem == "")
			var shown := String(d.label).to_lower()
			if d.has("bridge") and problem == "":
				var n: int = Bridges.span(world, defs, type, tile, world.pc_entity().pos).tiles.size()
				shown += " here (%d section%s)" % [n, "" if n == 1 else "s"]
			else:
				shown += " here"
				var gw: Dictionary = Building.ground_work(world, defs, type, tile) if problem == "" else {}
				if int(gw.get("tiles", 0)) > 0:   # 0.91.1: on trees, they come down first (Building.ground_work)
					shown += ", on %s: %s more to clear first, the wood left beside it" % ["trees" if gw.items.has("poles") else "stumps and brush", _duration(int(gw.minutes))]
			hud.untoast(PLACING_TOAST)   # 0.87: one prompt at a time (the last tap's, or "Tap where...")
			hud.toast(("Tap it again to plan the %s, or tap elsewhere to move it. Open any menu to cancel." % shown) if problem == "" else (problem + " Tap somewhere else."),
					Palette.TEXT, 30.0, PLACING_TOAST)
			return
		var at := _place_at
		_stop_placing()
		if d.has("bridge"):
			var n_before := world.plans.size()
			if _command({"type": "place_plan", "structure": type, "x": at.x, "y": at.y}):
				var n: int = world.plans.size() - n_before
				hud.toast("%s planned: %d section%s, each %s, with %s of work." % [d.label, n, "" if n == 1 else "s",
						Building.materials_words(defs, _inputs(d)), _duration(int(d.build.labour_hours * 60))], Palette.GOOD, 8.0)
			return
		if _command({"type": "place_plan", "structure": type, "x": at.x, "y": at.y}):
			# 0.29 (playtest: a field said "Bring ,"): some plans want only labour.
			var wants: String = Building.materials_words(defs, _inputs(d)) if not _inputs(d).is_empty() else ""
			hud.toast(("%s planned. Bring %s, then Do → work on it." % [d.label, wants]) if wants.strip_edges() != "" else ("%s planned. It needs only work: Do → work on it." % d.label), Palette.GOOD, 6.0)
		return
	var who = map_view.entity_at(tile)  # a person or, since slice 3, an animal
	# 0.85 (playtest: "Really hard to tap houses to get the chore board when someone is sleeping next
	# to the door tile... tapping next to a tile where someone is opens their talk page"): on a
	# building's tile only someone standing on that very tile takes the tap; on open ground the
	# near miss still finds them
	if who != null and who.pos != tile and world.structure_at(tile) != null:
		who = null
	if who != null:
		if map_view.together_with(who).size() > 1:
			_open_which(who)   # 0.29: several on one tile: ask which
		else:
			_tapped_who(who)
		return
	# 0.38 playtest ("on each hut, a list of chores outside... that I can read"): a
	# tap on a dwelling reads its household's chore board.
	var s_at = world.structure_at(tile)
	if s_at == null:
		s_at = Rafts.hull_over(world, defs, tile)   # 0.82: a longship's bow or stern finds the boat
	if s_at != null and Graves.is_grave(defs, s_at):   # 0.45: who lies here (what tapping the body said)
		_open_grave(s_at)
		return
	if s_at != null and Graves.is_marker(defs, s_at):   # 0.96: whose burial ground, and (its head) moving it
		_open_ground_marker(s_at)
		return
	if s_at != null and Farming.is_field(defs, s_at):   # ...and a tap on a field, its own line of it
		var line: Array = Chores.field_line(world, defs, s_at)
		hud.toast(line[1] + " (Tap a hut for the whole board.)", line[2], 6.0)
		return
	if s_at != null and int(defs.get_def("structures", s_at.type).get("capacity", 0)) > 0:
		var pl := String(world.map.place_at(tile).get("id", ""))
		if pl != "":
			_open_chores(pl, s_at)   # (0.45: and the hut's own settings, under the board)
			return
	if s_at != null and (Buildings.purpose(defs, String(s_at.type)) != "" or _hosting_here(s_at) or Upgrades.target(defs, String(s_at.type)) != "" or Saplings.is_planting(defs, String(s_at.type))   # 0.54: a young tree or bush: how long it has
			or Wear.wears(defs, String(s_at.type)) or Wear.clearable(defs, s_at)   # 0.46: or it can be raised; 0.47: or it wears, or it's a ruin to clear
			or not Lazy.l("res://sim/systems/plans.gd").site_plans(defs, String(s_at.type)).is_empty()):   # 0.54.2: or a ruin's plans to work out
		_open_building(s_at)   # 0.40: a storehouse, granary, infirmary...: what it is for and how it stands (0.45: a well, its setting)
		return
	# Tapping open ground no longer plans a route: the d-pad walks (playtest, 2026-11-12).
	# walk_to stays in the simulation for the AI and tests; set ROUTE_BY_TAP to bring it back.
	if ROUTE_BY_TAP:
		_command({"type": "walk_to", "x": tile.x, "y": tile.y})


func _tapped_who(who) -> void:
	if who.kind == "animal":
		_open_animal(who)
	elif who.kind == "child":
		_open_child(who)   # 0.84
	else:
		_open_talk(who)


## 0.29 (playtest: "quite difficult to click on people when they're standing on top of each
## other... present it nicely with pictures"): only when several stand on one tile, a tap
## or a hold there lists them, each with the picture the map shows, to choose from.
func _open_which(who) -> void:
	_stop_time()
	var crowd: Array = map_view.together_with(who)
	crowd.sort_custom(func(a, b): return (a.kind == "person" and b.kind != "person") or (a.kind == b.kind and a.id < b.id))
	sheet.open("Who?")
	sheet.note("%d are standing together here." % crowd.size())
	for e in crowd:
		var one = e
		var words := ""
		if one.kind == "animal":
			var ad: Dictionary = defs.get_def("animals", one.animal)
			words = "%s%s" % [("%s · %s" % [one.name, String(ad.label).to_lower()]) if one.ai.has("named") else ad.label, " · hostile" if one.hostile else (" · kept" if one.owner != -1 else (" · feral" if Feral.is_feral(one) else ""))]   # (0.64: a named cat by its name)
		else:
			var doing: String = map_view._doing_words(one)
			words = one.name + ((" · " + doing.to_lower()) if doing != "" else "")
		sheet.next_nav = true   # 0.51.1: the button opens a page
		sheet.next_chips = _child_chips(one) if one.kind == "child" else _magic_things(one).map(func(t): return {"icon": t.tex, "id": "magic:" + String(t.spell)})   # 0.69.1: what makes them sparkle, as its pictures (0.84: a child, their upkeep)
		sheet.row(words, "Choose", func(): _tapped_who(one), Palette.DANGER if _red(one) else Palette.TEXT, Callable(), map_view.picture_of(one.id))
	sheet.fit()


func _date_words() -> String:
	var cal: Dictionary = defs.config.calendar
	return "%s, day %d · Year %d" % [Clock.season(world.time, cal).capitalize(), Clock.day_of_season(world.time, cal), Clock.year(world.time, cal)]


## 0.27 (playtest: "tapping forage shouldn't need a second tap to work, just start. Same with
## learning"): what was just chosen begins at once: the Wait toggle goes on and time runs.
func _begin() -> void:
	if _sleeping or not world.pc_entity().alive:
		return
	if not hud.hold_button.button_pressed:
		hud.hold_button.button_pressed = true   # (emits toggled: _on_hold_started)


## 0.87 (playtest: "'Tap again to plan the X here' appears after I've tapped to plan the building
## there"): the prompts while a building is placed are toasts of their own key, taken down when the
## placing ends (planned, cancelled by a sheet, another building chosen). The "tap it again" prompt
## stays up 30 s and the toasts stack (0.68), so it sat over the "planned" toast after the second tap.
const PLACING_TOAST := "placing"

func _stop_placing() -> void:
	if _placing != "" or _place_at.x >= 0 or _moving_ground != "":
		_moving_ground = ""
		_placing = ""
		_place_at = Vector2i(-1, -1)
		map_view.set_ghost("", Vector2i.ZERO, true)
		map_view.show_ground("")   # 0.97
		hud.untoast(PLACING_TOAST)


func _on_hold_started() -> void:
	if _sleeping:
		return
	if _in_arena() and arena.done:   # 0.66: the bout is over: its card (Again, Change setup, Leave)
		hud.hold_button.set_pressed_no_signal(false)
		arena.open_results()
		return
	# 0.62.1: the toggle says Fight with their side fighting within sight: tapped, the player joins
	# it (the foe the stance picks: Combat.join), and time runs on, slowed, as in any fight
	var pc := world.pc_entity() if world != null else null
	if pc != null and pc.alive and pc.action == null and not Combat.in_combat(world, pc) and not Combat.side_fight(world, pc, true).is_empty():
		_apply({"type": "join_fight"})
		dirty = true
	holding = true
	_acc = 0.0
	map_view.centre()


func _on_hold_ended() -> void:
	if not holding or _pad_held:
		return
	_fight_paused = world != null and _fight_near(world.pc_entity())   # 0.70: tapped off in a fight: it waits for the player
	holding = false
	_catch_up()
	if dirty:
		_save_async()


## 0.46: time stopping runs what the frames had asked for (a frame or two's ticks), so the world
## holds still where it was going to be, as when each frame's ticks ran whole.
func _catch_up() -> void:
	if world == null or not _cross.is_empty():   # (0.79: a crossing's worker has the world)
		return
	_finish_step()
	if _run_to > world.time:
		Commands.advance_some(world, defs, _run_to)
		_ran_out()


## 0.51.1: another world takes over: what the frames had asked of the old one is dropped. It
## was the old world's time: caught up on the new one (by _replace_world's _stop_time), a new
## world was run on to where the old one had got to, 26 days, behind "Founding the world", and
## its player died of thirst before it was seen. The old world's half-run step goes with it.
func _drop_run() -> void:
	_fight_seen_at = -1
	_step = null
	_run_to = 0
	_run_watch = {}
	_acc = 0.0


## Time stops (sleep, death, a menu, a break...): the toggle shows it.
func _stop_time() -> void:
	_catch_up()
	if dirty:
		_save_wanted = true   # 0.79: the game pausing itself saves (the save policy): now if still, else at the next still moment
	holding = false
	_pad_held = false
	_finishing_step = false
	_tap_waiting = false
	_tap_owed = Vector2i.ZERO
	hud.set_running(false)
	if map_view != null:
		map_view.refresh_marks()   # 0.95: a tend that ended the job clears its drop before the screen stands still


## 0.61: a d-pad walk refused where it stands (`walk_dir` marked it `blocked`).
static func _pushing_at_nothing(pc) -> bool:
	return pc.action != null and pc.action.type == "walk" and pc.action.has("dir") and bool(pc.action.get("blocked", false))


## 0.74: a d-pad walk standing on a tile it is laying as it walks (`lay` owed).
static func _laying_tile(pc) -> bool:
	return pc != null and pc.action != null and pc.action.type == "walk" and pc.action.has("dir") and (pc.action.has("lay") or pc.action.has("thorn"))   # (1.1: or a tree being sung into a thornwall)


## 0.61: a d-pad walk with no step under way: refused, or landed and its next not yet asked for
## (a path being laid is work under way).
static func _pad_waits(pc) -> bool:
	return pc.action != null and pc.action.type == "walk" and pc.action.has("dir") \
			and (bool(pc.action.get("blocked", false)) or (pc.action.path.is_empty() and not pc.action.has("lay") and not pc.action.has("thorn")))


## The d-pad: walking that way while it's held, time running; the dead zone just waits.
func _on_pad(dir: Vector2i) -> void:
	if _sleeping or not world.pc_entity().alive:
		return
	_hold_world()   # 0.49: time is about to run
	if not _pad_held and _crosses_laying(world.pc_entity(), dir):
		_stop_paving()   # 0.74: a fresh press another way stops laying as you walk; the step goes on that way
	if not _pad_held and not _finishing_step:
		_acc = 0.0
		map_view.centre()
	_finishing_step = false
	_pad_held = true
	_pad_dir = dir
	hud.set_running(false)  # 0.15 (playtest): touching the pad ends a Wait or Work toggle
	holding = true
	var pc := world.pc_entity()
	if dir == Vector2i.ZERO:
		if pc.action != null and pc.action.type == "walk" and not pc.action.has("lay"):   # (0.74: a tile being laid goes on: the dead zone waits)
			pc.action = null
	else:
		# Tile-locked, as Pokémon Red/Blue walks: a new direction takes hold when the step
		# under way lands, not mid-stride (re-aiming a half-made step is what looked jerky
		# when the thumb rolled). _process issues the next step from _pad_dir as each ends.
		var mid_step: bool = pc.action != null and pc.action.type == "walk" and pc.action.has("dir") \
				and not pc.action.path.is_empty() and int(pc.action.progress) > 0
		_tap_waiting = mid_step   # 0.62.1: this touch's own step not yet begun (the last one is landing)
		_tap_owed = Vector2i.ZERO
		if not mid_step and _edge_cross(dir):
			return   # 0.79: off the map's edge: the next map, asked
		if not mid_step:
			var why := _apply({"type": "walk_dir", "dx": dir.x, "dy": dir.y})
			if why != "":
				hud.toast(why, Palette.MUTED, 1.5)
	dirty = true


## 0.74 (playtest: "add cancel path-laying by moving, just like moving cancels everything else.
## really annoying when i accidentally start laying a path in the wrong place and have to scramble
## for a menu"): a tile being laid as you walk (the step waits on its labour) and a fresh press of
## the pad (not a held thumb rolling) in another direction than the walk's. Held steady, or pressed
## again the same way (a step a tap), the laying goes on.
static func _crosses_laying(pc, dir: Vector2i) -> bool:
	var a = pc.action
	return dir != Vector2i.ZERO and pc.alive and a != null and a.type == "walk" and a.has("dir") and a.has("lay") \
			and Vector2i(int(a.dir[0]), int(a.dir[1])) != dir


## Laying as you walk off (the `pave` command, which leaves the tile under way unlaid), and said.
func _stop_paving() -> void:
	if _apply({"type": "pave", "path": ""}) == "":
		hud.toast("Stopped laying paths as you walk.", Palette.TEXT, 2.5)


func _on_pad_released() -> void:
	if not _pad_held:
		return
	_hold_world()
	_pad_held = false
	var _pad_dir_was := _pad_dir
	_pad_dir = Vector2i.ZERO
	var pc := world.pc_entity()
	# 0.62.1 (playtest: "A tap on the pad sometimes doesn't step (a 50 ms tap); a 120 ms hold always
	# steps"): a step begun is finished, however short the touch. A lift before the step's first
	# tick (progress 0: the press and the lift in one frame, or a frame whose ticks hadn't reached
	# it) dropped it. And a tap that came while the last step was still under way is owed its own
	# step: taken when that one lands (`_tap_owed`), not lost with the lift.
	if _tap_waiting:
		_tap_owed = _pad_dir_was
	_tap_waiting = false
	if pc.action != null and pc.action.type == "walk" and pc.action.has("dir") and pc.action.has("lay") and not pc.action.path.is_empty():
		pc.action.path = []   # 0.86: a tile under way, the next step already asked for by the held pad: the tile alone is finished
		pc.action.progress = mini(int(pc.action.progress), int(pc.action.get("lay_left", 0)))   # (a tap meanwhile is still owed its step: _tap_owed)
	if pc.action != null and pc.action.type == "walk" and pc.action.has("dir") and (not pc.action.path.is_empty() or pc.action.has("lay")):
		_finishing_step = true  # under way: let it finish (_process keeps time running until then; 0.53: and the path being laid on it)
		return
	_tap_owed = Vector2i.ZERO
	holding = hud.hold_button.button_pressed  # the toggle may still be on
	if pc.action != null and pc.action.type == "walk" and pc.action.has("dir"):
		pc.action = null   # (0.79: no save on the pad's lift: the save policy)


func _satisfy(prop: String) -> void:
	var need := Commands.need_for(defs, prop)
	if need != "" and _command({"type": "satisfy", "need": need}):
		hud.toast(_had_words(prop), Palette.GOOD, 4.0)


## The year at a glance (0.28): a tap on the date.
func _open_year() -> void:
	if _sleeping:
		return
	_stop_time()
	var cal: Dictionary = defs.config.calendar
	var days: int = int(cal.season_days)
	var seasons: Array = cal.seasons
	sheet.open("The year")
	var line := UI.label(full_status_line(), 14, Palette.TEXT)   # 1.2 (status_full_text): the line the tap was on, whole
	line.set_meta("full_line", true)
	sheet.add(line)
	var here: int = Clock.day_of_season(world.time, cal)
	var now: String = Clock.season(world.time, cal)
	var next: String = seasons[(seasons.find(now) + 1) % seasons.size()]
	# 1.2 (season_sheet_text; the designer: "fix the text on the season overview sheet", to WRITING.md):
	# the day and the next season, without the year's sums; the key says what each colour is, plainly
	sheet.note(year_day_words(now, here, days, next), Palette.TEXT)
	var card := YearCard.new()
	card.setup(defs, world.time, Climate.temperature(world, defs))   # 1.0: the live land's band
	sheet.add(card)
	sheet.note(year_key_words(), Palette.MUTED)
	sheet.fit(0.8)


## The year sheet's first words: "Spring, day 3 of 15. Summer comes in 13 days." (the last day: "...
## Summer comes tomorrow.").
static func year_day_words(now: String, here: int, days: int, next: String) -> String:
	var left := days - here + 1
	return "%s, day %d of %d. %s comes %s." % [now.capitalize(), here, days, next.capitalize(), "tomorrow" if left == 1 else "in %d days" % left]


## The key under the year card: each colour once, in plain words; the animals that roam named from
## the data ("wolves").
func year_key_words() -> String:
	var roam := []
	for aid in defs.listed("animals"):
		var a: Dictionary = defs.get_def("animals", aid)
		if bool(a.get("hostile", false)) and a.has("spawn") and not a.spawn.get("seasons", []).is_empty():
			roam.append(Livestock.plural(defs, String(aid)))
	var bits := ["Green: when to sow.", "Gold outline: when that crop is ready.", "Grey: when it can be gathered.", "Pale green: when animals graze."]
	if not roam.is_empty():
		bits.append("Red: when %s roam." % Words.and_list(roam))
	bits.append("The temperature bars run from the coldest days to the warmest.")
	return " ".join(bits)


## 0.25: a round of the lesson's minigame. Time stops while it's played.
func _open_practice() -> void:
	var pc := world.pc_entity()
	var teacher = _teacher_of(pc)
	if teacher == null or _sleeping or not pc.alive:
		return
	_stop_time()
	# 0.71 (playtest: "MINIGAME COMPLEXITY should rise with level"): the round is as involved as
	# the player's level in the skill (0 while it is still being taught)
	var sk := String(teacher.action.skill)
	minigames.open(sk, teacher.name, float(pc.skills.get(sk, 0.0)), first_game_of_lesson(teacher))
	_show_lesson_bar(teacher)


## 1.0 (tap_start_first): whether this is the lesson's first game ("Tap to start" lets the player
## read the game's words; the games after start at once). A lesson is the teacher's promise: the
## same teacher and the promise begun at the same time is the same lesson.
var _lesson_played := ""
func first_game_of_lesson(teacher) -> bool:
	var c: Dictionary = teacher.ai.get("commit", {})
	var key := "%d:%d" % [int(teacher.id), int(c.get("since", -1))]
	if key == _lesson_played:
		return false
	_lesson_played = key
	return true


## 1.0 (designer: "Show a total lesson length progress bar somewhere in the minigame (and label
## it)"): the whole lesson's bar on the game's screen, with the games still in it. The dream's
## lesson is its four games; a lesson in a skill still being unlocked ends when it is learned, but
## its promised time is the most it runs, so that is what the bar shows.
func _show_lesson_bar(teacher) -> void:
	if teacher == null:
		minigames.set_lesson(-1.0, "")
		return
	if Dreaming.active(world) and Dreaming.lesson_share(world) >= 0.0:
		var left_d: int = maxi(0, Dreaming.LESSON_ROUNDS - Dreaming.lesson_rounds(world))
		minigames.set_lesson(Dreaming.lesson_share(world), _games_left(left_d))
		return
	var c: Dictionary = teacher.ai.get("commit", {})
	var left: int = maxi(0, int(c.get("left", int(c.get("until", world.time)) - world.time)))
	var whole: int = int(c.get("of", 0))
	if whole <= 0:
		whole = maxi(1, world.time - int(c.get("since", world.time)) + left)
	minigames.set_lesson(1.0 - float(left) / float(maxi(whole, left)), _games_left(ceili(float(left) / float(Sim.PRACTICE_SECONDS))))


func _games_left(n: int) -> String:
	return "this is the last game" if n <= 1 else "about %d games left" % n


## A round is over: the score becomes lesson time (`practise`), and half an hour passes
## (the teacher's time, as it would have). Says what it came to on the game's own screen.
const PRACTICE_MINUTES := Sim.PRACTICE_SECONDS / 60   # 0.51.2: the sim keeps the teacher for it

func _on_practice_round(score: float) -> void:
	var pc := world.pc_entity()
	var teacher = _teacher_of(pc)
	if teacher == null:
		minigames.say("The lesson is over.", Palette.MUTED, false)
		return
	var sk: String = teacher.action.skill
	var label: String = String(defs.get_def("skills", sk).label).to_lower()
	var before: float = float(pc.skills.get(sk, 0.0))
	var learnt: float = float(pc.learning.get(sk, 0.0))
	var err := _apply({"type": "practise", "score": score})
	if err != "":
		minigames.say(err, Palette.TEXT, false)
		return
	# 0.46: the round's half hour runs a slice a frame (it was one frame of the whole world:
	# The player's "lag when flipping the last card"); the result is said once it has passed.
	minigames.say("Resting between lessons...", Palette.MUTED, false)
	_busy = {"end": world.time + PRACTICE_MINUTES * 60, "then": _practice_said.bind(score, sk, label, before, learnt, teacher)}


## 0.46: what came of a practice round, once its half hour has passed.
func _practice_said(score: float, sk: String, label: String, before: float, learnt: float, teacher) -> void:
	var pc := world.pc_entity()
	var last: Dictionary = world.events[-2].data if world.events.size() >= 2 and world.events[-2].kind == "practised" else {}
	for i in range(world.events.size() - 1, maxi(-1, world.events.size() - 12), -1):
		if world.events[i].kind == "practised":
			last = world.events[i].data
			break
	var hours: float = float(last.get("hours", Sim.PRACTICE_HOURS * score))
	var words := "A poor round: no more than standing by would have taught." if hours < 0.05 else "%s: %s of the lesson in one go." % [
			"Well done" if score >= 0.75 else ("Not bad" if score >= 0.4 else "A start"), _duration(int(hours * 60.0))]
	if pc.skills.has(sk) and float(pc.skills[sk]) > before:
		words += " +%d %s xp." % [roundi((float(pc.skills[sk]) - before) * XP_PER_LEVEL), label]
	elif pc.learning.has(sk):
		words += " %s of %s hours of %s taught." % [_num(snappedf(float(pc.learning[sk]), 0.1)), _num(float(defs.get_def("skills", sk).get("teaching_hours_to_unlock", 0))), label]
	elif pc.skills.has(sk) and learnt > 0.0:
		words += " You have learned %s." % label
	if float(last.get("pleased", 0.0)) > 0.0:
		words += " %s is pleased with you (+%d regard)." % [teacher.name, roundi(float(last.pleased))]   # 0.30
	var still = _teacher_of(world.pc_entity())
	var going: bool = still != null and not Requests.lesson_over(world, still.ai.get("commit", {"until": 0}))   # 0.51.2: spent at the round's end
	if Dreaming.active(world) and Dreaming.lesson_rounds(world) > 0:   # 0.99.1: the dream's lesson is four games, and says which
		var played: int = mini(Dreaming.lesson_rounds(world), Dreaming.LESSON_ROUNDS)
		words = "Game %d of %d. %s" % [played, Dreaming.LESSON_ROUNDS, words]
		going = going and Dreaming.lesson_share(world) >= 0.0
	minigames.say(words + ("" if going else " The lesson is over."), Palette.GOOD if score >= 0.4 else Palette.TEXT, going)
	if going:
		_show_lesson_bar(still)
	else:
		minigames.set_lesson(1.0, "over")
	_refresh_hud()


## 0.23 (playtest: "Wren eats what?"): what was just eaten or drunk, and where it came from,
## from the `satisfied` event the command just recorded.
func _had_words(prop: String) -> String:
	var pc := world.pc_entity()
	var verb := "eats" if prop == "nutrition" else "drinks"
	var ev: Dictionary = {}
	for i in range(world.events.size() - 1, maxi(-1, world.events.size() - 6), -1):
		if world.events[i].kind == "satisfied" and world.events[i].who.has(pc.id):
			ev = world.events[i]
			break
	if ev.is_empty():
		return "%s %s." % [pc.name, verb]
	if ev.data.has("from"):  # the ground: a stream, a ford
		return "%s %s from the %s." % [pc.name, verb, EventText.drank_from(defs, String(ev.data.from))]   # 0.94: "from the well" (a structure), not "the water"
	var used: Dictionary = ev.data.get("used", {})
	var stored: Dictionary = ev.data.get("from_store", {})
	var mated: Dictionary = ev.data.get("from_mate", {})   # 0.83.2: a band-mate's pack beside you
	var packed := {}
	for item in used:
		var n: int = int(used[item]) - int(stored.get(item, 0)) - int(mated.get(item, 0))
		if n > 0:
			packed[item] = n
	if not mated.is_empty():
		var mate = world.entities.get(int(ev.data.get("mate", -1)))
		var theirs: String = "%s's %s" % [String(mate.name) if mate != null else "the band", EventText._items(defs, mated)]
		if packed.is_empty() and stored.is_empty():
			return "%s %s %s%s." % [pc.name, verb, theirs, _little_words(prop, used)]
		var mine: Dictionary = packed.duplicate()
		for item in stored:
			mine[item] = int(mine.get(item, 0)) + int(stored[item])
		return "%s %s %s and %s%s." % [pc.name, verb, EventText._items(defs, mine), theirs, _little_words(prop, used)]
	var where := ""
	var place := "the %s's store" % String(defs.get_def("structures", String(ev.data.get("store", ""))).get("label", "store")).to_lower() if not stored.is_empty() else ""
	if stored.is_empty():
		where = "%s from the pack" % EventText._items(defs, packed)
	elif packed.is_empty():
		where = "%s from %s" % [EventText._items(defs, stored), place]
	else:
		where = "%s from the pack and %s from %s" % [EventText._items(defs, packed), EventText._items(defs, stored), place]
	return "%s %s %s%s." % [pc.name, verb, where, _little_words(prop, used)]


## 0.63 (finding 9: Eat took 10 turnips at once, and didn't say why): a meal of many of something
## that does little for the need each, "" otherwise. 0.68 (playtest: "What's this 'only a mouthful'
## thing every time I eat? Is that indicative of something I don't understand?"): the words are
## the number instead, what one piece does for the need: ": +3 food each" (a meal of two kinds:
## ": berries +1.5, turnip +3 food each"), so ten turnips read as ten of +3 at a glance.
const LITTLE_EACH := 4.0   # a turnip (3), roots (3), berries (1.5)...: under this a piece, it takes a handful
const LITTLE_MANY := 4
func _little_words(prop: String, used: Dictionary) -> String:
	var n := 0
	var most := 0.0
	for item in used:
		n += int(used[item])
		most = maxf(most, float(defs.get_def("items", String(item)).get("properties", {}).get(prop, 0.0)))
	if n < LITTLE_MANY or most <= 0.0 or most >= LITTLE_EACH:
		return ""
	var need := "food" if prop == "nutrition" else "water"
	var items: Array = used.keys()
	items.sort()
	if items.size() == 1:
		return ": +%s %s each" % [_num(float(defs.get_def("items", String(items[0])).get("properties", {}).get(prop, 0.0))), need]
	var bits := PackedStringArray()
	for item in items:
		bits.append("%s +%s" % [String(defs.get_def("items", String(item)).get("label", item)).to_lower(), _num(float(defs.get_def("items", String(item)).get("properties", {}).get(prop, 0.0)))])
	return ": %s %s each" % [", ".join(bits), need]


## 0.31+ (playtest: "I end up sleeping at weird times, need options to just rest a bit or
## nap"): the Sleep button opens Rest: relax an hour awake, nap two hours, or sleep till rested.
func _open_rest() -> void:
	if _sleeping or not world.pc_entity().alive:
		return
	if _in_arena():
		hud.toast("No resting in the Arena.", Palette.MUTED)
		return
	var pc := world.pc_entity()
	if pc.action != null and pc.action.type == "sleep":
		_on_sleep()
		return
	_stop_time()
	var why := Commands.sleep_refusal(world, defs)
	sheet.open("Rest")
	sheet.terse = true   # 0.65: the rows say it; what each does is held for
	var rest_id := ""
	for id in defs.ids("needs"):
		if defs.get_def("needs", id).change.driver == "awake":
			rest_id = id
	if rest_id != "":   # 0.65 (playtest): the top bar's rest bar, its number at the end
		var rd: Dictionary = defs.get_def("needs", rest_id)
		sheet.bar_row(Pictures.stat(rest_id), String(rd.label), float(pc.needs[rest_id]), 100.0, Hud.SEVERITY[_severity(rd, Needs.stage_of(defs, pc, rest_id))])
	# 0.65 (playtest: "Relax for an hour", "Nap for two hours", "Sleep til rested"; no descriptions):
	# the rows say it; why not, when it can't be, is under each
	var min_h := int(defs.config.person.get("min_sleep_hours", 6))
	# 0.65 (phase 2): what each gives back, a green chip ([rest]+2, +14, to 100), about (a bed's comfort adds)
	var per_h := float(defs.get_def("needs", rest_id).change.get("sleep_restores_per_hour", 0.0)) if rest_id != "" else 0.0
	var have := float(pc.needs.get(rest_id, 100.0)) if rest_id != "" else 100.0
	for r in [["Relax for an hour", 60, {"type": "relax", "hours": 1.0}, "Sit quietly, awake: a little rest back, and a little better for it.", per_h * Needs.RELAX_SHARE],
			["Nap for two hours", 120, {"type": "sleep", "hours": 2.0}, "A light sleep of a couple of hours: some rest back, though less than a night's.", per_h * 2.0 * Needs.NAP_SHARE],
			["Sleep til rested", min_h * 60, {"type": "sleep"}, "At least %d hours: a night's sleep." % min_h, 100.0 - have]]:
		var cmd: Dictionary = r[2]
		var gain := minf(float(r[4]), 100.0 - have)
		sheet.compact({"icon": Pictures.stat("rest"), "words": String(r[0]), "enabled": why == "", "sub": why if why != "" else String(r[3]),
				"chips": [{"id": "rest", "text": Rows.signed(float(roundi(gain))), "tone": "good"}] if gain >= 0.5 else [],
				"act": func():
					sheet.close()
					_on_sleep(cmd)})
	sheet.fit()


func _on_sleep(cmd := {"type": "sleep"}) -> void:
	if _sleeping or not _busy.is_empty() or _in_arena():
		return
	_finish_step()
	var pc := world.pc_entity()
	if not (pc.action != null and pc.action.type == "sleep"):
		var why: String = Worship.pray_refusal(world, defs, pc) if String(cmd.get("type", "")) == "pray" else Commands.sleep_refusal(world, defs)   # 0.60: a prayer needs a shrine of your god (0.87), not tiredness
		if why != "":
			hud.toast(why, Palette.MUTED)
			return
	_stop_time()
	if dirty and not _in_arena() and not _saves_held:   # 0.79: sleep beginning saves (the save policy): whole, as the night's picture comes up (the night runs the world, so no slice could wait for it)
		store.save_async(world, defs, version, false)
		dirty = false
		_save_wanted = false
		_saved_msec = Time.get_ticks_msec()
	_sleeping = true
	_night = {"cmd": cmd, "kind": String(cmd.get("type", "sleep")), "t": 0.0, "p": 0.0, "begun": false, "done": false}
	_show_night(pc)


## 0.74 (the phone's log: a 4.9 s frame as the player, in a break, was lain down by their own AI):
## that night is run inside the step under way (Sim.Minute's part 4), so the step is taken on a
## slice a frame (`_run_on`) under the night's picture, the pad and the buttons idle (`_sleeping`),
## as a night chosen from the menu. Nothing is caught up first: the step is the night.
func _owed_night() -> void:
	holding = false
	_pad_held = false
	_finishing_step = false
	_tap_waiting = false
	_tap_owed = Vector2i.ZERO
	_run_watch = {}
	_acc = 0.0
	hud.set_running(false)
	_sleeping = true
	var pc := world.pc_entity()
	_night = {"cmd": {"type": "sleep"}, "kind": "sleep", "t": 0.0, "p": 0.0, "begun": false, "done": false, "step": true,
			"since": world.time, "hours": _night_hours(pc, {})}
	_show_night(pc)


func _show_night(pc) -> void:
	_night_pic.t = 0.0
	_night_pic.p = 0.0
	_night_pic.scene = _night_scene(pc)
	if String(_night.get("kind", "")) == "pray":   # 0.88: a prayer has its own picture: the stones, the god's flame and stars
		_night_pic.scene["where"] = "pray"
		_night_pic.scene["god"] = Gods.of(pc)
	_night_pic.modulate.a = 0.0
	_night_pic.visible = true
	_night_pic.queue_redraw()


## 0.63 (playtest: "the sleep screen shows a tent on green grass with a campfire, though Yara sleeps
## in her hut in deep winter"): what the night's picture shows: where `pc` lies (a hut or stone
## house, a tent, or the open), the season, a fire by them, and what falls from the sky.
func _night_scene(pc) -> Dictionary:
	var where := "open"
	var d = world.dwelling_at(pc.pos) if pc.pos != null else null
	if d != null:
		var dd: Dictionary = defs.get_def("structures", String(d.type))
		if dd.has("tent"):
			where = "tent"
		elif int(dd.get("capacity", 0)) > 0:
			where = "stone" if String(d.type).begins_with("stone") else "hut"
	var sky: String = Weather.sky(world, defs)
	var falling := ""
	if sky == "snow" or (sky == "storm" and Weather.freezing(world, defs)):
		falling = "snow"
	elif sky in ["rain", "storm"]:
		falling = "rain"
	return {"where": where, "season": Clock.season(world.time, defs.config.calendar),
			"fire": pc.pos != null and world.warmth_at(pc.pos) > 0.0, "falling": falling}


## 0.46: a frame of the night: the picture fades in, then the sleep (or rest) begins and runs a
## slice a frame; once it is over the sky pales to dawn, the map is drawn as it now is, and the
## picture fades away. The same world as running the night in one go (Commands.rest_some).
func _night_tick(delta: float) -> void:
	var n := _night
	n.t = float(n.t) + delta
	_night_pic.t = float(n.t)
	if not bool(n.begun):
		_night_pic.modulate.a = minf(1.0, float(n.t) / NIGHT_FADE_IN)
		if float(n.t) < NIGHT_FADE_IN:
			_night_pic.queue_redraw()
			return
		n.begun = true
		if not bool(n.get("step", false)):   # (0.74: an owed night is the step's: nothing to ask for)
			var cmd: Dictionary = n.cmd.duplicate()
			cmd["begin"] = true
			var err := _apply(cmd)
			var pc0 := world.pc_entity()
			if err != "" or pc0.action == null or not String(pc0.action.type) in ["sleep", "relax"]:
				if err != "":
					hud.toast(err, Palette.TEXT)
				n.done = true
				n.done_t = n.t
				n.failed = true
			else:
				n.since = world.time
				n.favour = Gods.favour(pc0)   # 0.97: to say on waking how favour moved in the night (FaithLog.overnight)
				n.limit = Commands.night_limit(world, defs) if pc0.action.type == "sleep" else int(pc0.action.until)
				n.hours = _night_hours(pc0, n.cmd)
	if not bool(n.done):
		# 0.74: an owed night (_owed_night) is the step under way, taken on a slice a frame
		var over: bool = _run_on() if bool(n.get("step", false)) else Commands.rest_some(world, defs, world.pc_entity(), int(n.limit), SLEEP_SLICE_USEC)
		if over:
			n.done = true
			n.done_t = n.t
			n.p_end = float(n.p)
			dirty = true
			_save_async()
			map_view.refresh()
			_refresh_hud()
			_seen_events = world.events.size() - _wake_events()
			_purged_seen = world.events_purged   # 0.72.2: a night's purge is already behind the cursor (it showed ~1000 old events again on waking)
			hud.toast(_woke_message() if String(n.kind) == "sleep" else (prayer_words() if String(n.kind) == "pray" else "You rest a while, and feel a little better for it."), Palette.TEXT, 4.0)
			if String(world.pc_entity().ai.get("petition", {}).get("kind", "")) == "trip_end":
				_open_petition.call_deferred()   # 1.2 (band_disband_told): the band's question, asked in the night, waits for you on waking
			if String(n.kind) == "sleep":   # 0.76: a dream, said with waking (its event is behind the cursor)
				for i in range(world.events.size() - 1, maxi(-1, world.events.size() - 8), -1):
					if String(world.events[i].kind) == "woke":
						break
					if String(world.events[i].kind) == "dream":
						hud.toast_after(AimText.dream(world, defs, world.events[i]), Palette.CASTER, 7.0)
						break
			if String(n.kind) == "sleep":   # 0.50: the morning's line: who could use a hand
				var line := SightText.morning(world, defs, world.pc_entity(), Sight.top(Sight.helpful(_sight_reading(true))))
				if line != "" and line != _last_morning:   # (a band camped near for a week is said once, not every morning)
					hud.toast_after(line, Palette.TEXT, 7.0)
				_last_morning = line
				# 0.97 (the designer: "I wake up in the morning and my favour is down from 100 to like 30. I can't
				# tell why"): the night's answered prayer (it costs favour), taboo, or fade, said with waking
				var fl: String = FaithLog.overnight(world, defs, world.pc_entity(), int(n.since), int(n.get("favour", Gods.favour(world.pc_entity()))))
				if fl != "":
					hud.toast_after(fl, Palette.TEXT, 8.0)   # (ink: HEARTH is for the few big moments, test_toast_colours074)
				# 0.96 (playtest: "Suddenly I have someone named Hulda in my village, where the fuck did they come from? No notifications"): who came to live at home, or left it, in the night (the night's events are behind the cursor)
				for i in range(maxi(0, world.events.size() - 400), world.events.size()):
					var nev: Dictionary = world.events[i]
					if int(nev.t) >= int(n.since) and String(nev.kind) in ["moved", "joined", "settled", "told_to_leave", "turned_out"] and _mine(nev):
						hud.toast_after(EventText.told(nev, world, defs), Palette.GOOD if String(nev.data.get("to", nev.data.get("place", ""))) == Places.home_id(world, world.pc_entity()) else Palette.TEXT, 8.0)
		else:
			n.p = minf(0.9, float(world.time - int(n.since)) / maxf(600.0, float(n.hours) * Clock.HOUR))
	if bool(n.done):
		var failed: bool = bool(n.get("failed", false))
		var after: float = float(n.t) - float(n.done_t)
		n.p = 0.0 if failed else lerpf(float(n.p_end), 1.0, clampf(after / NIGHT_DAWN_SECONDS, 0.0, 1.0))
		var out: float = after - (0.0 if failed else NIGHT_DAWN_SECONDS)
		if out >= 0.0 and not failed and String(n.kind) == "sleep" and float(n.cmd.get("hours", 0.0)) <= 0.0 and not bool(n.get("help_checked", false)):   # (a night's sleep, not a nap)
			n.help_checked = true
			if _help_dream():   # 1.2 (help_dreams): the dawn goes straight into the dream's page
				_night = {}
				_night_pic.visible = false
				_sleeping = false
				map_view.centre()
				return
		_night_pic.modulate.a = clampf(1.0 - out / NIGHT_FADE_OUT, 0.0, 1.0)
		if out >= NIGHT_FADE_OUT:
			_night = {}
			_night_pic.visible = false
			_sleeping = false
			map_view.centre()
			return
	_night_pic.p = float(n.p)
	_night_pic.queue_redraw()


## 1.2 (help_dreams; the designer: "for tutorial dreams to go on in the game when the player sleeps,
## after the night scene (the moon over the building): one full-screen page like the in-between pages"):
## on waking from a night's sleep, with the setting on (Menu → Settings, Help dreams) and outside the
## tutorial dream, the page for what was just met (HelpDreams.due), marked shown as it opens, so it is
## never shown twice, even if the app is closed on it. True when a page opened. The page is modal, time
## stands still under it, and Wake closes it.
func _help_dream() -> bool:
	if world == null or _in_dream() or not ScreenSettings.is_help_dreams_on():
		return false
	var args := OS.get_cmdline_user_args()
	if "--world-dir" in args and not "--help-dreams" in args:   # (the screen checks keep a world of their own and sleep nights: a page over their screen only where a check asks for it, as `--no-title`)
		return false
	var pc := world.pc_entity()
	if pc == null or not pc.alive:
		return false
	var topic := HelpDreams.due(world, defs)
	if topic == "" or not BetweenScreens.HELP.has(topic):
		return false
	HelpDreams.mark(world, topic)
	dirty = true
	_stop_time()
	_between().open_help(defs, Pictures.figure(world, defs, pc), topic, func(): _save_async())
	return true


## 0.85 (the designer: "A prayer currently toasts 'amen'. Make it fantasy and themed per god"): the
## toast as you rise from a prayer: a line to your own god (Gods.prayer_line: a few each, by a hash),
## then the hour's good.
func prayer_words() -> String:
	var pc := world.pc_entity()
	var g := Gods.of(pc)
	return "\"%s\" You rise from an hour's prayer%s, a little the better for it." % [Gods.prayer_line(world, defs, pc), (" to %s" % Gods.name_of(defs, g)) if g != "" else ""]


## How long the night (or rest) should take, game hours, for the picture's sky: rest back to
## full at the hour's rate, at least min_sleep_hours, at most max_sleep_hours; a nap or a rest
## its hours.
func _night_hours(pc, cmd: Dictionary) -> float:
	if float(cmd.get("hours", 0.0)) > 0.0:
		return float(cmd.hours)
	var cp: Dictionary = defs.config.person
	for id in defs.ids("needs"):
		var c: Dictionary = defs.get_def("needs", id).change
		if c.driver == "awake":
			var h: float = (100.0 - float(pc.needs.get(id, 100.0))) / maxf(0.1, float(c.sleep_restores_per_hour))
			return clampf(h, float(cp.get("min_sleep_hours", 6)), float(cp.max_sleep_hours))
	return float(cp.max_sleep_hours)


# --- a need, explained -------------------------------------------------------------------

func _open_need(id: String) -> void:
	if not world.pc_entity().alive:
		return
	_stop_time()
	if _in_dream():
		Dreaming.mark(world, "need")   # 0.99 (npe_teach_basics): the first night's "what's behind a need" step
	var pc := world.pc_entity()
	if id == "_body":
		if _hurt_now(pc) or Combat.in_combat(world, pc):  # slice 3: the chip is HP then (0.91.1: a lasting injury alone leaves it Mood)
			_open_health()
		else:
			_open_mood()
		return
	var d: Dictionary = defs.get_def("needs", id)
	sheet.open(d.label)
	var st := Needs.stage_of(defs, pc, id)
	# 0.65 (phase 2): the top bar's bar and its number, its stage in its colour beside it
	sheet.bar_row(Pictures.stat("need_warmth" if id == "warmth" else id), String(d.label), float(pc.needs[id]), 100.0, Hud.SEVERITY[_severity(d, st)])
	if not st.is_empty():
		sheet.note(String(st.label), Hud.SEVERITY[_severity(d, st)] if _severity(d, st) > 0 else Palette.MUTED)
	if Hardening.words(defs, pc, id) != "":
		sheet.note(Hardening.words(defs, pc, id), Palette.GOOD)
	var c: Dictionary = d.change
	match c.driver:
		"constant":
			sheet.note("Runs down steadily: empty after %d hours with nothing. %s" % [int(c.empty_after_hours), _hint(id)])
			var home_id := Places.home_id(world, pc)
			if d.get("satisfied_by", "") == "nutrition" and home_id != "" and not Places.is_group_home(home_id):   # 0.38: the shared figure
				var fd: Dictionary = Places.food_days(world, defs, home_id, Raids.per_day_food(defs), true)   # 0.57: less the herd's share
				sheet.heading("At home")   # 0.65: the days at a glance, then the sentence
				sheet.chip_line([{"id": "food", "text": _food_days_words(float(fd.days)), "tone": "good" if float(fd.days) >= 5.0 else ("" if float(fd.days) >= 2.0 else "bad")},
						{"text": "for"}, {"id": "people", "text": "×%d" % int(fd.people)}])   # (0.66.1: as the stores say it)
				sheet.note(("At home: no food in the stores for the %d who live there." % int(fd.people)) if float(fd.days) <= 0.0 else "At home: food for about %s for the %d who live there, in every store counted together." % [_days_words(float(fd.days)), int(fd.people)],
						Palette.GOOD if float(fd.days) >= 5.0 else (Palette.HEARTH if float(fd.days) >= 2.0 else Palette.DANGER))
				_feed_note(home_id)   # 0.54.2: and the animals'
		"awake":
			sheet.note("Runs down while you're awake; sleep brings it back, quicker in a comfortable bed.")
			if c.has("night"):   # 0.43: sleep cycles
				sheet.note("It runs down faster at night, from %02d:00 to %02d:00." % [int(c.night.from), int(c.night.until)])
			# 0.50.3 (playtest: "if I'm tired I should work slower"): the pace of work, from the stages' work_pace
			var pace: float = Needs.work_pace(defs, pc)
			sheet.note(("Working at %d%% pace: the more tired, the slower the work." % roundi(pace * 100.0)) if pace < 0.995
					else "Rested enough to work at full pace.", Palette.HEARTH if pace < 0.995 else Palette.MUTED)
		"exposure":
			var air := Weather.air_temp(world, defs, world.time)
			var felt := Needs.felt_temperature(world, defs, pc)
			var clothes := Needs.carried_property(defs, pc, "insulation")
			var roof := Needs._property_here(world, defs, pc, "insulation")
			var fire := Needs.fire_warmth(world, defs, pc.pos)
			sheet.note("It feels like %d°C here; %s is comfortable at %d°C and above." % [roundi(felt), pc.name, int(c.comfortable_c)], Palette.TEXT)
			sheet.heading("Why")
			# 0.65 (phase 2): each part a chip with its picture, gains green ([warmth]+8°, the fire +6°)
			sheet.chip_line([{"text": "Air %d°" % roundi(air), "tone": "bad" if air < 0.0 else ""},
					{"id": "warmth", "text": "+%d°" % roundi(clothes * c.degrees_per_insulation), "tone": "good" if roundi(clothes * c.degrees_per_insulation) > 0 else ""},
					{"icon": Pictures.of(defs, "structure:hut"), "text": "+%d°" % roundi(roof * c.degrees_per_insulation), "tone": "good" if roundi(roof * c.degrees_per_insulation) > 0 else ""},
					{"id": "need_warmth", "text": "+%d°" % roundi(fire), "tone": "good" if roundi(fire) > 0 else ""}])
			var glow := Needs.glow_warmth(world, defs, pc)   # 0.43 (playtest: "Hearthglow... it's not listed when I click warmth")
			if float(glow.c) > 0.0:
				sheet.note("%s: +%d°C, %s" % [String(defs.get_def("spells", String(glow.spell)).get("label", "A warmth spell")), roundi(float(glow.c)), _glow_words(pc, glow)], Palette.GOOD)
			var wet_c: float = Weather.exposure_c(world, defs)   # 0.31
			if wet_c > 0.0:
				var roofed: bool = Needs._property_here(world, defs, pc, "weatherproofing") > 0.0
				var cover: float = minf(1.0, Needs.carried_property(defs, pc, "weatherproofing") * float(defs.config.climate.weather.get("cover_per_proofing", 0.0)))
				sheet.note(("%s: kept off by the roof" % Weather.words(world, defs)) if roofed else "%s: -%d°C out in it%s" % [Weather.words(world, defs), roundi(wet_c * (1.0 - cover)),
						" (a cape keeps some off)" if cover > 0.0 else " (a reed cape would keep some off)"])
				if Needs.Drench.storming(world) and not roofed:   # 0.98 (storms)
					sheet.note("Out in a storm you get drenched: go in under a roof.", Palette.HEARTH)
			var dw: String = Needs.Drench.words(pc)   # 0.98 (storms): wet through, it says so, and what dries it
			if dw != "":
				sheet.note(dw, Palette.DANGER if Needs.Drench.level(pc) >= Needs.Drench.DRENCHED_AT else Palette.HEARTH)
		"from_bonds":
			sheet.note("Comes from the people about you: living and working together, talk, feasts, and friends.")
			for part in Needs.together_parts(world, defs, pc, c):   # 1.0 (belonging_lonely): everyday life together
				var tw: String = String(TOGETHER_WORDS.get(String(part[0]), ""))
				if tw != "" and float(part[1]) >= 0.5:
					sheet.note(tw, Palette.GOOD)
			if pc.ai.has(Bent.FIT):   # 0.54: sharing the village's view, and the land about home
				var fv: float = Bent.fit_home(pc)
				sheet.note("%s (%+d)" % [Bent.fit_words(world, defs, pc) if Bent.fit_words(world, defs, pc) != "" else "Neither at one nor at odds with your village's ways.", roundi(float(c.get("per_shared_view", 0.0)) * fv)], Palette.GOOD if fv > 0.0 else Palette.HEARTH)
			if pc.ai.has(Bent.LAND_FIT):
				var lf: float = Bent.land_fit(pc)
				var lw: String = Bent.land_words(world, defs, pc)
				if lw != "":
					sheet.note("%s (%+d)" % [lw, roundi(float(c.get("per_shared_land", 0.0)) * lf)], Palette.GOOD if lf > 0.0 else Palette.HEARTH)
			for r in Bent.said_by(world, defs, pc):
				sheet.note("You %s." % String(r[1]), Palette.HEARTH if String(r[0]) == "g" else Palette.GOOD)
			var ww: String = Worship.own_words(world, defs, pc)   # 0.60: the day of prayer kept
			if ww != "":
				sheet.note(ww, Palette.GOOD)
	if not st.is_empty():
		sheet.heading("Now")
		var eff: Dictionary = st.get("effects", {})
		if eff.has("mood"):
			sheet.note("Mood %d." % int(eff.mood))
		if eff.has("capacity"):
			sheet.note("Working and walking at %d%% speed." % roundi(eff.capacity * 100.0))
		if eff.has("kills_after_hours"):
			sheet.note("Losing health: fatal after about %d hours like this." % int(eff.kills_after_hours), Palette.DANGER)
	for m in pc.modifiers:
		if m.get("need", "") == id:
			if c.driver == "from_bonds":  # a need from bonds: the modifier scales what they give (the dark art, slice 6)
				sheet.note("Lasting: company gives %s (%s)." % ["more" if m.rate_mult < 1.0 else "less", _source_words(String(m.get("source", "")))])
			else:
				sheet.note("Lasting: runs %s (%s)." % ["slower" if m.rate_mult < 1.0 else "faster", _source_words(String(m.get("source", "")))])
	sheet.fit()


## Whose warmth spell it is and how long it holds: "your own, for 3 h 20 min more", or
## "Hale's, while you stay within 2 tiles of him (1 h 05 min more)".
func _glow_words(pc, glow: Dictionary) -> String:
	var by = world.entities.get(int(glow.by))
	if by == null:
		return ""
	var left := _duration(maxi(0, int((int(by.glow.get("until", world.time)) - world.time) / 60)))
	if int(glow.by) == pc.id:
		return "your own, for %s more" % left
	return "%s's, while you stay within %d tiles (%s more)" % [by.name, int(defs.config.person.warm_radius), left]


## What adds to and takes from `e`'s mood, as chips: the starting point, each need's stage that
## moves it, each moodlet, and (0.80) sickness, which the sum always had and the sheet left out.
## Your own Mood sheet, and (0.80) the Talk sheet of someone you know well (_mood_known).
## 0.88: `part` "lift" for what lifts the mood (needs well met, good moodlets), "weigh" for the
## starting point and what weighs on it, "" for all (the Talk sheet's).
func _mood_weighing(e, part := "") -> Array:
	var base := int(defs.config.person.base_mood)
	var weighing := [] if part == "lift" else [{"text": "Start %d" % base, "colour": Palette.MUTED, "title": "Starting point",
			"body": "Everyone starts from %d, which is content: what follows adds or takes away. Needs well met lift it toward thriving (%d and up)." % [base, int(defs.config.person.get("thriving_mood", 75))]}]
	for id in defs.ids("needs"):
		var wl: Dictionary = Needs.well_of(defs, e, id)   # 0.88: a need well met
		if not wl.is_empty() and part != "weigh":
			weighing.append({"text": "%s %+d" % [String(wl.label), int(wl.mood)], "colour": Palette.GOOD, "title": String(defs.get_def("needs", id).label),
					"body": "%s (%s): %+d to mood while it holds." % [defs.get_def("needs", id).label, String(wl.label).to_lower(), int(wl.mood)]})
		if part == "lift":
			continue
		var st := Needs.stage_of(defs, e, id)
		var v: float = st.get("effects", {}).get("mood", 0.0)
		if v != 0.0:
			var stage_w := String(st.get("label", st.id)).to_lower()
			var said := _stage_said(e, id, stage_w, e.id == world.pc)   # 0.91: "Wanting a bed of their own -4"
			weighing.append({"text": "%s %+d" % [_cap(said), int(v)], "colour": Palette.GOOD if v > 0.0 else Palette.HEARTH, "title": String(defs.get_def("needs", id).label),
					"body": "%s (%s): %+d to mood while it lasts." % [defs.get_def("needs", id).label, said, int(v)]})
	for c in ([] if part == "lift" else e.conditions):
		var sd: Dictionary = Disease.stage_def(defs, c)
		var sv: float = float(sd.get("effects", {}).get("mood", 0.0))
		if sv != 0.0:
			var sick_w := String(sd.get("label", "unwell"))
			weighing.append({"text": "%s %+d" % [_cap(sick_w), int(sv)], "colour": Palette.HEARTH, "title": String(defs.get_def("diseases", String(c.id)).get("label", "Sickness")),
					"body": "%s (%s): %+d to mood until it passes." % [defs.get_def("diseases", String(c.id)).get("label", "Sickness"), sick_w, int(sv)]})
	for ml in e.moodlets:
		if (part == "lift" and int(ml.value) <= 0) or (part == "weigh" and int(ml.value) > 0):
			continue
		var left := _duration(int((int(ml.until) - world.time) / 60))
		weighing.append({"text": "%s %+d" % [String(ml.why).capitalize(), int(ml.value)], "colour": Palette.GOOD if int(ml.value) > 0 else Palette.HEARTH, "title": String(ml.why).capitalize(),
				"body": "%s: %+d, for %s more." % [String(ml.why).capitalize(), int(ml.value), left]})
	return weighing


## 0.80 (designer: "Orrin is really sad for some reason and I can't figure out how to find out why
## in the UI"): whose mood, and why, you can read: your household, a friend, or someone who thinks
## KNOW_FRIEND of you.
func _mood_known(e, regard: float) -> bool:
	var pc := world.pc_entity()
	if regard >= KNOW_FRIEND or not Social.bonds_between(world, pc.id, e.id, "friend").is_empty():
		return true
	var h := Places.home_id(world, e)
	return h != "" and h == Places.home_id(world, pc)


## 0.80: someone in a bad spell, and you know a calming: cast it from their Talk sheet (it eases
## everyone in a bad spell within its reach: Magic.calm_person). Unknown, a word on how it's had.
func _calm_row(who) -> void:
	if not who.in_break:
		return
	var pc := world.pc_entity()
	var sp := Magic.spell_with(defs, pc, "calm")
	var who_id: int = who.id
	if sp == "":
		sheet.note("A calming would ease a bad spell; someone who knows the spell could cast it.", Palette.MUTED)
		return
	var sd: Dictionary = defs.get_def("spells", sp)
	var radius := int(sd.get("effect", {}).get("radius", 4))
	var far := pc.pos == null or who.pos == null or maxi(absi(pc.pos.x - who.pos.x), absi(pc.pos.y - who.pos.y)) > radius
	var why := ("Within %d tiles of %s first." % [radius, who.name]) if far else Magic.can_cast(world, defs, pc, sp, pc)
	sheet.next_icon = Pictures.spell(defs, sp)   # 0.99 (spade_icon): the spell's own picture
	sheet.action("Cast %s on %s · %s" % [String(sd.label).to_lower(), who.name, Magic.cost_words(defs, sp)],
			why if why != "" else "Eases %s's bad spell: it ends once food, water, and warmth are seen to, and they feel %+d for %d hours." % [who.name, Magic.CALM_PERSON_MOOD, int(sd.get("effect", {}).get("hours", 6))],
			why == "", func():
				_command({"type": "cast", "spell": sp})
				_open_talk(world.entities[who_id]))


func _open_mood() -> void:
	var pc := world.pc_entity()
	sheet.open("Mood")
	var m := Needs.mood(defs, pc)
	# 0.39 ("a bit less wordy"): the mood as a row, what's weighing as chips (a tap for each).
	var low := int(defs.config.person.break_below_mood)
	var base := int(defs.config.person.base_mood)
	var thrive := int(defs.config.person.get("thriving_mood", 75))
	sheet.stat("Mood", str(roundi(m)), m / 100.0, "%s · %d is content" % [_mood_word(m).to_lower(), base],
			"%s: %d of 100 (%s). %d is content; needs well met lift it, and from %d you are thriving and learn a little faster. Below %d, a bad spell becomes possible: for some hours you look after yourself and nothing else." % [pc.name, roundi(m), _mood_word(m), base, thrive, low],
			Palette.GOOD if m >= 50.0 else (Palette.HEARTH if m >= float(low) else Palette.DANGER))
	var lifting := _mood_weighing(pc, "lift")   # 0.88: what lifts, then what weighs
	if not lifting.is_empty():
		sheet.heading("What's lifting %s" % pc.name)
		sheet.chips(lifting)
	sheet.heading("What's weighing on %s" % pc.name)   # 0.84 (words): whose, as the Character sheet's "Mood in full" row says it
	sheet.chips(_mood_weighing(pc, "weigh"))
	# --- 0.39 seam: more lines for the Mood sheet go here, above the standing needs. ---
	_share_row(pc)   # 0.50: what the household thinks of the work you do
	_standing_notes(pc)
	if pc.health < 100.0:
		sheet.heading("Health")
		sheet.stat("Health", str(roundi(pc.health)), pc.health / 100.0, "recovers while nothing does harm",
				"Health %d of 100: drained by a need at its worst, recovering while nothing is doing harm. At 0, death." % roundi(pc.health), Palette.DANGER)
	sheet.fit()


# --- combat (slice 3): health, animals, stances, treatment --------------------------------

## The health sheet, from the HP chip: HP and Strength, each injury with what it does and
## whether it can still be treated, what helps, and mood (which the chip stood for).
func _open_health() -> void:
	var pc := world.pc_entity()
	sheet.open("Health")
	sheet.note("HP %d of %d: guard, back quickly with rest. Strength %d: what takes the blows once the guard is gone; at 0, death." % [
			pc.hp, pc.hp_max, int(pc.attributes.get("strength", STR_MAX))], Palette.TEXT)
	var hostiles: Array = Combat.hostiles_near(world, defs, pc)
	if Combat.in_combat(world, pc):
		sheet.note("In a fight with %s." % _foe_words(pc, hostiles), Palette.DANGER)
	elif not hostiles.is_empty():
		sheet.note("%s is near." % _cap(EventText.who_words(world, hostiles[0].id)), Palette.DANGER)
	_effect_rows(pc)   # 1.2 (health_effects_meaning)
	# 0.99 (health_sheet_redo; the designer: "It needs to tell me WHAT IS GOING TO HELP ME RIGHT NOW, and
	# also what I need to do to prevent it from getting worse"): Injuries and Sickness only when there are
	# some (what you have and how it takes you), Passing it on as before, then What helps: only what
	# helps you as you are, now and if it worsens (`_helps_rows`).
	var borne: Dictionary = pc.ai.get("sympathy", {})  # magic2: a hurt taken on by knitting someone's
	if not pc.injuries.is_empty() or not borne.is_empty():
		sheet.heading("Injuries")
	if not borne.is_empty():
		sheet.note("%s, borne for %s: it eases in %s." % [EventText.injury_label(defs, String(borne.injury)), EventText.who_words(world, int(borne.get("for", -1))),
				_duration(maxi(0, int(borne.until) - world.time) / 60)], Palette.HEARTH)
		var fx := _injury_effects_words(defs.get_def("injuries", String(borne.injury)))
		if fx != "":
			sheet.note("While it lasts: %s." % fx)
	for inj in pc.injuries:
		var treated: bool = inj.get("treated", false)
		var idef: Dictionary = defs.get_def("injuries", String(inj.get("id", "")))
		sheet.note(EventText.injury_words(world, defs, inj), Palette.MUTED if treated else Palette.DANGER.lightened(0.2))
		var effects := _injury_effects_words(idef)
		if effects != "":
			sheet.note("While it lasts: %s." % effects)
		var heals := float(idef.get("heals_after_days", 0.0))
		if heals > 0.0:
			sheet.note("Heals on its own after %d days." % int(heals))
	if not pc.conditions.is_empty():  # sickness (slice 5)
		sheet.heading("Sickness")
		for c in pc.conditions:
			var stage: Dictionary = Disease.stage_def(defs, c)
			var treated: bool = c.get("treated", false)
			sheet.note(_cap(Disease.words(world, defs, c)) + ".", Palette.MUTED if treated else Palette.DANGER.lightened(0.2))
			var fx_w := _stage_effect_words(stage, treated)
			if fx_w != "":
				sheet.note("How it takes you: %s." % fx_w)
			var ends: int = int(c.stage_since) + int(float(stage.days) * Clock.DAY) - world.time
			var stages: Array = defs.get_def("diseases", String(c.id)).stages
			if treated:
				sheet.note("Treated: it passes in %s." % _duration(maxi(0, ends) / 60), Palette.GOOD)
			elif int(c.stage) < stages.size() - 1:
				sheet.note("Next: %s, in %s." % [String(stages[int(c.stage) + 1].label), _duration(maxi(0, ends) / 60)])
	if pc.injuries.is_empty() and borne.is_empty() and pc.conditions.is_empty():
		sheet.note("Nothing ails you.", Palette.GOOD)
	_contagion_rows(pc)   # 0.50: keeping apart, keeping away (systems/contagion.gd)
	_helps_rows(pc)
	sheet.heading("Mood")
	var m := Needs.mood(defs, pc)
	sheet.note("%d of 100 (%s)." % [roundi(m), _mood_word(m)])
	sheet.nav("Mood in full", "What's weighing on %s." % pc.name, true, _open_mood)
	sheet.fit()


## 1.2 (health_effects_meaning; the designer: the health sheet says what each effect on the player
## means, "Drenched and the like", only those affecting them now): under "On you now", a line each,
## "Drenched: soaked through, so the cold bites harder...", the name in its status colour
## (view/effect_words.gd). Nothing when nothing is on them. Meta "effect" on each line: its name.
func _effect_rows(pc) -> void:
	var rows: Array = EffectWords.lines(world, defs, pc)
	if rows.is_empty():
		return
	sheet.heading("On you now")
	for r in rows:
		var t := RichTextLabel.new()
		t.bbcode_enabled = true
		t.fit_content = true
		t.scroll_active = false
		t.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		t.mouse_filter = Control.MOUSE_FILTER_PASS
		t.add_theme_color_override("default_color", Palette.TEXT)
		t.add_theme_font_size_override("normal_font_size", UI.px(13))
		t.add_theme_font_size_override("bold_font_size", UI.px(13))
		var c: Color = Hud.STATUS_COLOURS.get(String(r[2]), Palette.TEXT)
		t.text = "[b][color=#%s]%s[/color][/b]: %s" % [c.to_html(false), String(r[0]), String(r[1])]
		t.set_meta("effect", String(r[0]))
		t.set_meta("words", "%s: %s" % [String(r[0]), String(r[1])])
		sheet.add(t)


## 0.50 (systems/contagion.gd): on the Health sheet, what passes on and what can be done about
## it: keeping yourself apart while you carry it; keeping away from the sick at home.
func _contagion_rows(pc) -> void:
	var carrying := Contagion.carrying(defs, pc)
	var sick_home := 0
	var home := Places.home_id(world, pc)
	for o in Places.members(world, home):
		if o != pc and Contagion.carrying(defs, o):
			sick_home += 1
	if not carrying and sick_home == 0 and not pc.ai.has("shun"):
		return
	sheet.heading("Passing it on")
	if carrying:
		if Contagion.kept_apart(world, pc):
			sheet.note("You're keeping apart till you're well: those at home are far less likely to catch it from you, and you feel the loneliness.", Palette.MUTED)
		else:
			sheet.action("Keep apart till you're well", "Sleep and keep away from the others: a fifth as likely to pass it on under your roof and at home. Lonely.", true, func():
				_command({"type": "keep_apart"})
				_open_health())
	if sick_home > 0 or pc.ai.has("shun"):
		if int(pc.ai.get("shun", 0)) > world.time:
			sheet.action("Stop keeping away from the sick", "You keep your distance (%s left). It weighs on you." % _duration((int(pc.ai.shun) - world.time) / 60), true, func():
				_command({"type": "keep_away", "days": 0})
				_open_health())
		else:
			sheet.action("Keep away from the sick for three days", "%d at home %s something that passes on. Keeping your distance makes it a third as likely you catch it, and it weighs on you." % [sick_home, "has" if sick_home == 1 else "have"], true, func():
				_command({"type": "keep_away", "days": 3})
				_open_health())


## 0.99 (health_sheet_redo): a sickness stage's effects in words ("works and walks at 85%, mood -8").
func _stage_effect_words(stage: Dictionary, treated := false) -> String:
	var fx: Dictionary = stage.get("effects", {})
	var bits := []
	if float(fx.get("capacity", 1.0)) < 1.0:
		bits.append("you work and walk at %d%%" % int(round(float(fx.capacity) * 100.0)))
	if float(fx.get("mood", 0.0)) < 0.0:
		bits.append("mood %d" % int(fx.mood))
	if float(fx.get("kills_after_days", 0.0)) > 0.0 and not treated:
		bits.append("deadly within %d days" % int(fx.kills_after_days))
	return Words.and_list(bits)


## 0.99 (health_sheet_redo): the nearest living person who knows medicine, [person, tiles] (else []).
func _nearest_healer(pc) -> Array:
	var best = null
	var bd := 1 << 30
	for id in world.entity_ids():
		var e = world.entities[id]
		if e.kind != "person" or not e.alive or id == pc.id or e.pos == null or pc.pos == null or float(e.skills.get("medicine", 0.0)) < 1.0:
			continue
		var d := Combat.dist(e.pos, pc.pos)
		if d < bd:
			bd = d
			best = e
	return [] if best == null else [best, bd]


## 0.99 (health_sheet_redo): how a stage may clear by itself, in words: the day's chance as you are,
## abed, and cold or hungry ("" when it can't).
func _clears_words(pc, stage: Dictionary) -> String:
	var p := float(stage.get("effects", {}).get("breaks_per_day", 0.0))
	if p <= 0.0:
		return ""
	var bed_w := "your own bed" if pc.bed != null else "a bed of your own (you have none)"
	return "Abed in %s %d hours a day: %d%% a day it clears (%d%% up and about, %d%% cold or hungry)." % [
			bed_w, Disease.ABED_FULL, roundi(p * Disease.BREAK_NURSED * 100.0), roundi(p * 100.0), roundi(p * Disease.BREAK_NEGLECTED * 100.0)]


## 0.99 (health_sheet_redo): What helps, from the player's state as it is. Each sickness: what helps
## right now (treatment while there's time, abed where the stage can clear, the remedies that work at
## this stage, keeping from others), then what it turns to next and what helps then. Injuries in time
## to treat; HP back by rest only when it is down. Nothing that doesn't apply.
func _helps_rows(pc) -> void:
	var lines := []   # [text, colour]
	var self_treat := false
	var knows: bool = float(pc.skills.get("medicine", 0.0)) >= 1.0
	var nh := _nearest_healer(pc)
	var healer_w := ["Get treated", ""]   # [the ask, who and where]
	if knows:
		healer_w = ["Treat yourself (below)", ""]
	elif not nh.is_empty():
		var hrs := maxi(1, roundi(float(nh[1]) * 1.3 * float(defs.config.clock.get("tile_walk_seconds", 60)) / 3600.0))
		healer_w[1] = " Nearest who knows medicine: %s, %s (Talk, then Ask for treatment)." % [nh[0].name,
				"close by" if int(nh[1]) <= 12 else "%d hours' walk %s" % [hrs, Places.bearing(Rect2i(pc.pos, Vector2i.ONE), Vector2i(nh[0].pos))]]
	else:
		healer_w[1] = " You know of nobody who knows medicine."
	var open := Disease.treatable(world, defs, pc)
	for c in pc.conditions:
		var d: Dictionary = defs.get_def("diseases", String(c.id))
		var stages: Array = d.stages
		var stage: Dictionary = Disease.stage_def(defs, c)
		var dl := String(d.label).to_lower()
		if c.get("treated", false):
			lines.append(["%s: treated, it will pass." % _cap(dl), Palette.GOOD])
			continue
		var window: int = int(c.since) + int(float(d.get("treat_within_days", 0.0)) * Clock.DAY * Disease.treat_mult(world, defs, pc)) - world.time
		var next_at: int = int(c.stage_since) + int(float(stage.days) * Clock.DAY) - world.time
		var has_next: bool = int(c.stage) < stages.size() - 1
		var deadly: bool = float(stage.get("effects", {}).get("kills_after_days", 0.0)) > 0.0
		lines.append(["Right now (%s%s):" % ["" if pc.conditions.size() == 1 else dl + ", ", String(stage.label)], Palette.DANGER if deadly else Palette.TEXT])
		if c in open:
			self_treat = self_treat or knows
			var by := ("before it turns to %s (%s)" % [String(stages[int(c.stage) + 1].label), _duration(maxi(0, next_at) / 60)]) if has_next and next_at <= window else ("within %s" % _duration(maxi(0, window) / 60))
			lines.append(["• %s %s: then it goes no further.%s" % [healer_w[0], by, healer_w[1]], Palette.HEARTH])
		var clears := _clears_words(pc, stage)
		if clears != "":
			lines.append(["• " + clears, Palette.TEXT])
		var rem_now := []
		var rem_later := {}   # stage index -> names
		for h in Remedies.for_condition(defs, c):
			var nm := String(defs.get_def("items", String(h[0])).label).to_lower()
			if Inventory.count(pc.inventory, String(h[0])) > 0:
				nm += " (you carry it)"
			if int(h[1]) == int(c.stage):
				rem_now.append(nm)
			elif int(h[1]) > int(c.stage):
				rem_later[int(h[1])] = rem_later.get(int(h[1]), []) + [nm]
		if not rem_now.is_empty():
			lines.append(["• Remedies: %s." % Words.or_list(rem_now), Palette.TEXT])
		if clears == "" and rem_now.is_empty():
			lines.append(["• Bed rest and remedies won't help yet.", Palette.MUTED])
		if deadly:
			lines.append(["• Each day there's a chance you pull through.", Palette.TEXT])
		if bool(d.get("contagious", false)) and bool(stage.get("spreads", true)):
			lines.append(["• Keep apart from the others: it passes on.", Palette.TEXT])
		if has_next:
			var nx: Dictionary = stages[int(c.stage) + 1]
			var fxw := _stage_effect_words(nx).replace("you work and walk at ", "work ")
			lines.append(["Next, %s%s:" % [String(nx.label), (" (%s)" % fxw) if fxw != "" else ""], Palette.MUTED])
			if c in open and window <= next_at:
				lines.append(["• Too late to treat by then.", Palette.MUTED])
			var cw := _clears_words(pc, nx)
			if cw != "":
				lines.append(["• " + cw, Palette.MUTED])
			var later: Array = rem_later.get(int(c.stage) + 1, [])
			if not later.is_empty():
				lines.append(["• Remedies: %s." % Words.or_list(later), Palette.MUTED])
	var fresh: Array = Injuries.treatable(world, defs, pc)
	for inj in fresh:
		var idef: Dictionary = defs.get_def("injuries", String(inj.get("id", "")))
		var within := float(idef.get("treat_within_hours", 0.0))
		if within > 0.0:
			self_treat = self_treat or knows
			var left: int = int(inj.get("since", world.time)) + int(within * Clock.HOUR) - world.time
			lines.append(["• %s: %s within %s, or it lasts.%s" % [_cap(EventText.injury_label(defs, String(inj.id))), healer_w[0].to_lower(), _duration(maxi(0, left) / 60), healer_w[1]], Palette.HEARTH])
	var carried_r: Array = pc.inventory.filter(func(st): return Remedies.is_remedy(defs, String(st.item)) and Remedies.refusal(world, defs, pc, String(st.item)) == "")
	if not carried_r.is_empty():   # 0.46
		lines.append(["• Take now (Do, then Here): %s." % Work.list_words(carried_r.map(func(st): return String(defs.get_def("items", String(st.item)).label).to_lower())), Palette.GOOD])
	if int(pc.hp) < int(pc.hp_max):
		lines.append(["• HP: sleep brings it back.", Palette.TEXT])
	if lines.is_empty() and not self_treat:
		return
	sheet.heading("What helps")
	for ln in lines:
		sheet.note(String(ln[0]), ln[1])
	if self_treat:
		sheet.action("Treat yourself", "You know some medicine.", true, func():
			var err := _apply({"type": "treat", "target": pc.id})
			if err != "":
				hud.toast(err, Palette.TEXT, 4.0)
			_refresh_hud()
			_open_health())

## 0.50: the mice in a store, and what they cost it a day ("" when there are none to speak of).
func _mice_words(store) -> String:
	var m: int = int(store.get("mice", 0))
	if m < 50:
		return ""
	var share: float = Vermin.loss_share(defs, store)
	var how := "A few mice" if m < 300 else ("Mice in it" if m < 650 else "Overrun with mice")
	var cat := Vermin.cats_mult(world, defs, Places.home_id(world, world.pc_entity())) < 1.0
	return "%s: about %s%% of the food a day goes to them and the damp. Less kept, a granary or stone store, or a cat at home keeps them down%s." % [
			how, _num(snappedf(share * 100.0, 0.1)), " (yours is at it)" if cat else ""]


## Tapping an animal: what it is, Attack (hostile) or Hunt (not), or leave it. A kept
## animal (slice 5): whose it is, fed or hungry, its milk or eggs, Slaughter if it's yours.
## 0.84 (sim/systems/children.gd): a child at home. Few words (0.82): their picture, stage, age and
## home; when they are grown; their parents, each a row to their story; their family. Nothing to
## ask of them: a child is not asked, traded with or led (and has no needs to show).
func _open_child(who) -> void:
	if _sleeping or not world.pc_entity().alive:
		return
	_stop_time()
	var st: String = Children.stage(world, defs, who)
	var years := int(Children.years(world, defs, who))
	var home := Places.home_id(world, who)
	sheet.open(who.name)
	var line := "%s · %d" % [st.capitalize(), years]
	if home != "":
		line += " · of " + Places.label(world, home)
	sheet.note(line, Palette.TEXT, Pictures.figure(world, defs, who))
	# (playtest: "make sure when you tap a baby or child it's obvious to the player they're immortal
	# and require no upkeep other than a bed until they're 18")
	sheet.chip_line(_child_chips(who))
	sheet.note(_child_care_words(who), Palette.GOOD if who.bed != null else Palette.HEARTH)
	var ps: Array = Children.parents_of(who)
	if not ps.is_empty():
		sheet.heading("Parents")
		for pid in ps:
			var p = world.entities.get(int(pid))
			if p == null:
				continue
			var p_id := int(pid)
			sheet.next_nav = true
			sheet.row(("You" if p_id == world.pc else String(p.name)) + ("" if p.alive else " · died"), "Story", func(): _open_story(p_id), Palette.TEXT if p.alive else Palette.MUTED, Callable(), Pictures.figure(world, defs, p))
	var cid: int = who.id
	sheet.nav("Family", "", true, func(): _open_family(cid))
	sheet.fit()


## 0.84: a child's upkeep at a glance (the sheet, the inspector, Who?): their bed or none, safe
## until grown, and the years until then.
func _child_chips(who) -> Array:
	var come := int(defs.config.chronicle.come_of_age_years)
	var left := maxi(1, come - int(Children.years(world, defs, who)))
	return [{"id": "rest", "text": "Bed" if who.bed != null else "No bed", "tone": "good" if who.bed != null else "bad"},
			{"id": "safety", "text": "Safe to %d" % come, "tone": "good"},
			{"id": "time", "text": "%d yr%s" % [left, "" if left == 1 else "s"]}]


func _child_care_words(who) -> String:
	var come := int(defs.config.chronicle.come_of_age_years)
	return "Safe from harm until %d · needs only a bed%s" % [come, "" if who.bed != null else ": none free at home"]


func _open_animal(who) -> void:
	if _sleeping or not world.pc_entity().alive:
		return
	_stop_time()
	var pc := world.pc_entity()
	var d: Dictionary = defs.get_def("animals", who.animal)
	sheet.open(who.name)
	sheet.min_frac = 1.0   # 0.97 (the designer: the dog's sheet "is very very short and scrolls a lot, make it bigger"): up to the top bar, as a person's
	if not who.alive:
		sheet.note("Dead.")
		# 0.50.3 (playtest: "should be able to bury animal corpses just to keep the screen tidy"):
		# a quarter of an hour beside it and it's gone (Do lists it too).
		var dead_id: int = who.id
		var bwhy: String = Work.check(world, defs, pc, "bury_carcass").why if defs.has("processes", "bury_carcass") else "No way to bury it."
		if bwhy != "" and Lazy.l("res://sim/systems/animals.gd").carcasses_near(world, pc).filter(func(c): return c.id == dead_id).is_empty():
			bwhy = "Walk over to it first."
		sheet.action("Bury it", bwhy if bwhy != "" else "A quarter of an hour's digging, and it's gone. Nothing is left to take from it.", bwhy == "", func():
			if _command({"type": "work", "process": "bury_carcass", "repeat": false, "target": dead_id}):
				sheet.close()
				_begin())
		sheet.fit()
		return
	if Livestock.is_kept(who) or Feral.is_feral(who):   # (0.48: a feral one is tamed like a stray)
		_open_kept_animal(who, pc)
		return
	var state := "Unhurt" if who.hp >= who.hp_max else ("Hurt" if who.hp > 0 else "Badly hurt")
	if who.ai.has("asleep"):
		state += ". " + String(Lazy.l("res://sim/systems/slumber.gd").words(world, defs, who)).trim_suffix(".")   # 0.70: creep up on it
	var Companion = load("res://sim/systems/companion.gd")
	var tame: Dictionary = Companion.tames(defs, who)
	if not tame.is_empty():   # 0.31: a stray that can be won over
		var regard := Social.opinion(world, who.id, pc.id)
		var k = Companion.keeper(world, who)
		if k == pc:
			sheet.note("Your companion. They keep at your heel, go for whoever attacks you, and sleep by you under your roof. %s" % ("Fed today." if int(who.ai.get("fed_day", -9)) >= Clock.day(world.time) - 1 else "Not fed today: each day without, they think less of you, and below %d they go their own way." % int(tame.leaves_below)), Palette.GOOD)
			_name_row(who)   # 0.57
			_pet_feed_row(who)   # 0.72: hungry, fed from the pack or the stores at home
		else:
			sheet.note(("It trusts you (%d) and no longer runs from you. At %d it would follow you." if roundi(regard) >= int(tame.trusts_at) else "Wary of you (%d). Toss it something meaty: at %d it stops running from you, at %d it follows you.") % ([roundi(regard), int(tame.follows_at)] if roundi(regard) >= int(tame.trusts_at) else [roundi(regard), int(tame.trusts_at), int(tame.follows_at)]), Palette.TEXT)
		var why: String = Companion.cannot_feed(world, defs, pc, who)
		var target_id: int = who.id
		sheet.action("Toss them some food" if k != null else "Toss it some food", why if why != "" else "One %s." % String(defs.get_def("items", Companion.food_for(defs, who, pc)).label).to_lower(), why == "", func():
			_command({"type": "toss_food", "target": target_id})
			_open_animal(world.entities.get(target_id)) if world.entities.has(target_id) else sheet.close())
	else:
		sheet.note("%s. %s." % ["Hostile: it attacks when it's hungry" if who.hostile else ("Wary: it runs from anyone who comes close, but hurt it and it charges whoever did it, and brought to bay it turns and gores" if bool(d.get("charges_when_hurt", false)) else "Wary: it runs from anyone who comes close, but brought to bay it turns and gores" if bool(d.get("at_bay", false)) else "Wary: it runs from anyone who comes close"), state],
				Palette.DANGER if who.hostile else Palette.TEXT, Pictures.figure(world, defs, who))
	var drops := []   # 0.39: what it yields, as icons
	for s in d.get("drops", []):
		drops.append(_item_thing(String(s.item), 0, int(s.qty), "×%d" % int(s.qty)))
	sheet.icons(drops, "Yields")
	var who_id: int = who.id
	var fighting_it: bool = int(pc.combat.get("target", -1)) == who.id
	if who.hostile:
		sheet.action("Keep fighting" if fighting_it else "Attack", "Aggressive stance. The fight goes on while you hold or tap Fight.", true, func():
			_attack(who_id, false)
			sheet.close())
	elif tame.is_empty():   # (a stray isn't game)
		sheet.action("Hunt", _hunt_words(pc, d) + (" Asleep: creep up and your first blow lands before it stirs." if who.ai.has("asleep") else ""), true, func():
			_attack(who_id, true)
			sheet.close())
	sheet.action("Leave it", "", true, func(): sheet.close())
	sheet.fit()


## 0.61 (playtest: a rabbit's Hunt said "meat and hide" and "a sling helps" to someone carrying a
## bow): what this animal gives (its data's `drops`) and the ranged weapon the player has.
func _hunt_words(pc, d: Dictionary) -> String:
	var drops: Array = d.get("drops", [])
	var bow := String(Arms.hand(defs, pc, "ranged").get("item", ""))
	var shot := ("your %s helps" % String(defs.get_def("items", bow).get("label", bow)).to_lower()) if bow != "" else "a ranged weapon helps"
	return "%s. It will run: %s, and so does skill at hunting." % [("Attack it for %s" % _stack_list(drops)) if not drops.is_empty() else "Attack it", shot]


## A kept animal's sheet (slice 5): the place that keeps it, how it is (Livestock's
## words), and, for one of your own place, Slaughter from beside it; else how to get one.
func _open_kept_animal(who, pc) -> void:
	var place := Livestock.place_of(world, who)
	var mine: bool = place != "" and place == Places.home_id(world, pc)
	var stray: bool = not mine and Livestock.keeperless(world, defs, who)   # 0.38: its keepers are gone
	var feral: bool = Feral.is_feral(who)   # 0.48: gone wild, out on the land
	var owner_words: String = "Your" if mine else ("Nobody's" if stray else ("%s's" % _place_label(place) if place != "" else "Someone's"))
	if feral:
		sheet.note("%s %s" % [Feral.words(world, defs, who, pc), _feral_state(who)], Palette.TEXT, Pictures.figure(world, defs, who))
	else:
		sheet.note("%s %s. %s" % [owner_words, Livestock.label(defs, who.animal), Livestock.state_words(world, defs, who)],
				Palette.TEXT if not Livestock.hungry(who) else Palette.HEARTH, Pictures.figure(world, defs, who))
	var in_pen = Livestock.pen_at(world, defs, who.pos) if who.pos != null else null
	if in_pen != null:   # 0.57: the pen's room, and whether it's crowded
		sheet.note(Pens.words(world, defs, in_pen), Palette.MUTED)
	if mine:
		_name_row(who)   # 0.57: a cat of yours can be given a name
		_pet_feed_row(who)   # 0.72: a hungry pet of yours, fed from the pack or the stores at home
	var ld: Dictionary = Livestock.block(defs, who)
	if ld.has("product") and mine:   # 0.38: only of your own (a stray must be tamed first)
		var ypid := Livestock.process_for(defs, who.animal, "yield")
		if ypid != "":
			sheet.note("%s from beside it (Do). In winter it eats %s from the stores at home by itself." % [
					defs.get_def("processes", ypid).label, Words.or_list(_feed_words(who.animal))])
	var who_id: int = who.id
	if mine:
		# 0.50.3 (playtest: "is there a way to move animals between pens? ... all the hens in one
		# place, all the goats in one place"): on a rope to another pen of home.
		if int(who.ai.get("led_by", -1)) == pc.id:
			sheet.action("Let go", "It's on a rope behind you. Walk up to another pen at home and it goes in by itself; or let it go here.", true, func():
				if _command({"type": "let_go", "animal": who_id}):
					hud.toast("You let the %s go." % Livestock.label(defs, who.animal))
					sheet.close())
		else:
			var lwhy := Livestock.lead_refusal(world, defs, pc, who)
			sheet.action("Lead", lwhy if lwhy != "" else "On a rope behind you: walk to another pen at home and it goes in and stays there.", lwhy == "", func():
				if _command({"type": "lead_animal", "animal": who_id}):
					hud.toast("The %s follows you on a rope. Walk to another pen at home." % Livestock.label(defs, who.animal))
					sheet.close())
			var lpen = Livestock.pen_at(world, defs, who.pos)
			if lwhy == "" and lpen != null:
				var others := 0
				for o in Livestock.owned(world, place):
					if o != who and o.animal == who.animal and not Livestock.young(world, o) and Livestock.lead_refusal(world, defs, pc, o) == "" and Livestock.pen_group(world, defs, lpen).has(Livestock.pen_at(world, defs, o.pos)):
						others += 1
				if others > 0:
					var plural: String = Livestock.plural(defs, who.animal)
					sheet.action("Lead all the %s here" % plural, "%d grown %s in this pen, all on ropes behind you." % [others + 1, plural], true, func():
						if _command({"type": "lead_animal", "animal": who_id, "all": true}):
							var ev = world.events[-1] if not world.events.is_empty() else null
							hud.toast("%d %s follow you on ropes. Walk to another pen at home." % [int(ev.data.get("n", others + 1)) if ev != null and ev.kind == "led_animal" else others + 1, plural])
							sheet.close())
		var pid := Livestock.process_for(defs, who.animal, "slaughter")
		if pid != "":
			var near: bool = Livestock.near(world, defs, pc, who.animal).has(who)
			var drops := []
			for s in defs.get_def("animals", who.animal).get("drops", []):
				drops.append(defs.count_words(String(s.item), int(s.qty)))
			sheet.action("Slaughter", ("Yields %s. It can't be undone." % Work.list_words(drops)) if near else "Walk over to it first.", near, func():
				if _command({"type": "work", "process": pid, "target": who_id}):
					sheet.close()
					_begin())
	else:
		# 0.38 (playtest: Brackenford's goat, with nobody left there to buy it from): one whose
		# keepers are gone can be tamed and led home; one someone keeps is refused in words.
		if stray and not feral:
			sheet.note("Nobody lives at %s any more to keep it: it can be won over and led home. Not stealing." % Places.mid(world, place) if place != "" else "Nobody keeps it: it can be won over and led home.", Palette.MUTED)
		var row: Dictionary = Livestock.tame_row(world, defs, pc, who)
		if not row.is_empty():
			var tpid := String(row.pid)
			sheet.action(String(row.title), String(row.sub), bool(row.ok), func():
				if _command({"type": "work", "process": tpid, "target": who_id}):
					sheet.close()
					_begin())
		elif place != "":
			sheet.note("Not yours to take. Someone of %s may sell one: ask them." % Places.mid(world, place))
		if feral:   # 0.48: wild game too, for whoever would rather have the meat
			sheet.action("Hunt", "Attack it for %s. Tamed, it would give %s for years." % [_stack_list(defs.get_def("animals", who.animal).get("drops", [])),
					_feral_product(who)], true, func():
				_attack(who_id, true)
				sheet.close())
	sheet.action("Leave it", "", true, func(): sheet.close())
	sheet.fit()


## 0.48: how a feral animal is doing: grazing or going hungry, and young.
func _feral_state(who) -> String:
	var bits := PackedStringArray()
	if Livestock.grazing(world, defs, Livestock.block(defs, who)):
		bits.append("Grazing.")
	else:
		bits.append("Lean: winter is hard out here, and it would come to food readily.")
	if Livestock.young(world, who):
		bits.append("Young.")
	var herd_words: String = Lazy.l("res://sim/systems/herds.gd").words(world, defs, who)   # 0.70: asleep, huddled, wary
	if herd_words != "":
		bits.append(herd_words)
	return " ".join(bits)


func _feral_product(who) -> String:
	var ld: Dictionary = Livestock.block(defs, who)
	if not ld.has("product"):
		return "young"
	if bool(ld.product.get("yearly", false)):   # 0.54: a fleece
		return "%s once a year" % String(defs.get_def("items", String(ld.product.item)).label).to_lower()
	return "%s a day" % String(defs.get_def("items", String(ld.product.item)).label).to_lower()


## The nests beside the character (0.38 playtest), in the order they stand.
func _nests_beside(pc) -> Array:
	var out := []
	if pc.pos == null:
		return out
	for s in world.structures:
		if Livestock.is_nest(defs, s) and Places.touches(defs, s, pc.pos):
			out.append(s)
	return out


## A nest's sheet (0.38 playtest): its eggs, whether a hen sits and how long to hatching;
## set eggs from the pack, or take them back.
func _open_nest(nid: int) -> void:
	var nest = Livestock.structure(world, nid)
	var pc := world.pc_entity()
	if nest == null:
		sheet.close()
		return
	_stop_time()
	sheet.open("Nest")
	sheet.note(Livestock.nest_words(world, defs, nest), Palette.TEXT)
	var kind := Livestock.nest_kind(defs, nest.type)
	if kind == "":
		sheet.fit()
		return
	var hb: Dictionary = Livestock.hatching(defs, kind)
	var item := String(hb.item)
	var egg := String(defs.get_def("items", item).label).to_lower()
	var have := Inventory.count(pc.inventory, item)
	var why: String = Livestock.nest_refusal(world, defs, nest, item)
	if why == "" and have == 0:
		why = "You have no %ss with you." % egg
	var n := mini(have, Livestock.nest_room(defs, nest))
	var near: bool = pc.pos != null and Places.touches(defs, nest, pc.pos)
	if not near:
		why = "Walk over to it first."
	var sub := why if why != "" else "From your pack (%d). A fed %s beside it sits on them in %s; they hatch in %s days." % [have, Livestock.label(defs, kind), Words.or_list(hb.seasons), _trim_num(float(hb.days))]
	sheet.action(("Set %d %s%s" % [n, egg, "" if n == 1 else "s"]) if why == "" else ("Set %ss" % egg), sub, why == "", func():
		_command({"type": "store", "item": item, "qty": n, "at": nid})
		_open_nest(nid))
	if why == "" and n > 1:
		sheet.action("Set one %s" % egg, "", true, func():
			_command({"type": "store", "item": item, "qty": 1, "at": nid})
			_open_nest(nid))
	var inside: int = Livestock.nest_eggs(defs, nest)
	if inside > 0 and near:
		var warn: String = ("She gets up, and the clutch goes cold if no hen is back on it within %d hours." % Livestock.COLD_HOURS) if nest.has("hen") else ""
		sheet.action("Take the %ss back (%d)" % [egg, inside], warn, true, func():
			_command({"type": "take", "item": item, "qty": inside, "at": nid})
			_open_nest(nid))
	sheet.action("Leave it", "", true, func(): sheet.close())
	sheet.fit()


func _trim_num(x: float) -> String:
	return str(int(x)) if x == floorf(x) else "%.1f" % x


func _feed_words(kind: String) -> Array:
	var out := []
	for fp in Livestock.feed_processes(defs, kind):   # 0.35: a hen eats barley or seed corn
		for inp in defs.get_def("processes", fp).inputs:
			var w: String = defs.count_words(String(inp.item), int(inp.qty))
			if not w in out:
				out.append(w)
	return out


func _place_label(id: String) -> String:
	return Places.label(world, id)   # 0.45: a band's camp by its name, never "group:270"


## Attack (or hunt) an entity: aggressive stance (when the data has one), then the fight.
func _attack(target_id: int, hunt: bool) -> void:
	var pc := world.pc_entity()
	if defs.has("intents", "aggressive") and not pc.ai.has("card"):   # (0.75: a card in use is kept: it says how to fight)
		_command({"type": "stance", "intent": "aggressive", "method": String(pc.stance.get("method", "melee"))})
	if _command({"type": "attack", "target": target_id}):
		hud.toast("%s %s %s. Tap Fight to fight on." % [pc.name, "goes after" if hunt else "attacks", EventText.who_words(world, target_id)], Palette.TEXT, 3.0)


## 0.45 (playtest: "Need a button to wake people up if they're asleep, for bandit raids"): a shout
## that wakes the household within earshot (systems/rouse.gd); they face what's there by their stance.
func _rouse() -> void:
	var pc := world.pc_entity()
	var list: Array = Rouse.sleepers(world, defs, pc)
	if _command({"type": "rouse"}):
		var fell_in: Array = list.filter(func(o): return int(o.ai.get("follow", {}).get("l", -1)) == pc.id)   # 0.72.1: leading a band, they fall in
		hud.toast("%s shouts the house awake: %s.%s" % [pc.name, ", ".join(PackedStringArray(list.map(func(o): return String(o.name)))),
				(" %d fall in with you." % fell_in.size()) if not fell_in.is_empty() else ""], Palette.TEXT, 4.0)


## 0.45: shake one sleeper awake (the Talk sheet).
func _wake_one(who_id: int) -> void:
	var who = world.entities.get(who_id)
	if who != null and _command({"type": "wake", "of": who_id}):
		hud.toast("%s is awake%s." % [who.name, "" if Rouse.danger(world, defs, who) else ", and not pleased about it"], Palette.TEXT, 3.0)
		_open_talk(who)


func _set_stance(intent: String, method: String) -> void:
	_command({"type": "stance", "intent": intent, "method": method})


## 0.80: Flee, from the Stance sheet (the fight bar's big red button until 0.80): in the Arena it ends
## the bout (0.66); else the stance is Flee and, in a fight, the sheet closes and time runs, so you run.
const FLEE_ID := "flee"

func _flee() -> void:
	if _in_arena():
		sheet.close()
		arena.flee()
		return
	if not _command({"type": "flee"}):
		return
	var pc := world.pc_entity()
	if Combat.in_combat(world, pc):
		sheet.close()
		_begin()   # (a fight doesn't start the clock by itself on Flee: the tap to run is this one)
	elif _fight_near(pc) or not Combat.hostiles_near(world, defs, pc).is_empty():
		sheet.close()   # (not in it yet: the pad is yours, to get away)
	else:
		_open_stance()


## 0.41: someone else's stance: what they fight as, why, and every other way they could be
## asked to fight, each with whether they would (Stances.refusal) — a tap asks.
func _open_their_stance(who) -> void:
	if not _knows_how_they_fight(who):
		return
	_stop_time()
	var pc := world.pc_entity()
	var cur_i: String = who.stance.get("intent", "defensive")
	var cur_m: String = who.stance.get("method", "melee")
	sheet.open("How %s fights" % who.name)
	var p: Dictionary = Stances.preferred(world, defs, who)
	sheet.note("%s · %s. %s" % [_cap(_stance_label("intents", cur_i)), _cap(_stance_label("methods", cur_m)),
			"As you asked them." if who.ai.has("stance_asked") else _cap(String(p.why)) + "."], Palette.TEXT)
	var near: bool = pc.pos != null and who.pos != null and (who.pos - pc.pos).length() <= 1.5
	var who_id: int = who.id
	for kind in ["intents", "methods"]:
		sheet.heading("Ask them to fight" if kind == "intents" else "With")
		for row in _stance_rows(kind):
			var id: String = row[0]
			var mine: bool = id == (cur_i if kind == "intents" else cur_m)
			var want_i: String = id if kind == "intents" else cur_i
			var want_m: String = cur_m if kind == "intents" else id
			var why: String = "Walk over first." if not near else Stances.refusal(world, defs, pc, who, want_i, want_m)
			var b := sheet.action(("● " if mine else "") + String(row[1]), ("Already so." if mine else (why if why != "" else PlainNotes.of(String(defs.get_def(kind, id).get("notes", ""))))), not mine and why == "", func():
				_command({"type": "ask_stance", "of": who_id, "intent": want_i, "method": want_m})
				var last: Dictionary = world.events[-1] if not world.events.is_empty() else {}
				if String(last.get("kind", "")) == "reply":
					hud.toast(String(last.data.text), Palette.GOOD if String(last.data.kind) == "agreed" else Palette.TEXT, 4.0)
				_open_their_stance(world.entities[who_id]))
			if mine:
				Sheet.tint(b, Palette.HEARTH)
				# "Already so." is the stance they have, not a refusal: not in a refusal's red
				# (0.83.2: the line is inside the button since 0.82, no longer the row under it)
				for face in b.get_children():
					for under in face.get_children():
						if under is Label and under.has_meta("inside"):
							under.add_theme_color_override("font_color", Palette.MUTED)
	sheet.fit()


## 0.67: the formation someone follows, on their Talk sheet: its picture, its name and who leads
## it. Your own household and your followers', a friend's, or anyone's who follows you; a stranger's
## ways aren't known.
func _following_row(who, known: bool) -> void:
	var pc := world.pc_entity()
	var fol: Array = Formations.follows(world, defs, who)
	var lead = fol[0]
	var k := String(fol[1])
	if lead == null or k == "" or not defs.has("formations", k):
		return
	if not (known or lead == pc or Places.home_id(world, who) == Places.home_id(world, pc)):
		return
	var row := HBoxContainer.new()
	row.name = "FollowingRow"
	row.add_theme_constant_override("separation", 8)
	var pic := FormationPic.new(defs, k)
	pic.custom_minimum_size = Vector2(64, 52)
	row.add_child(pic)
	var by: String = "they lead" if lead == who else ("you lead" if lead == pc else "%s leads" % lead.name)
	var l := UI.label("%s · %s" % [String(defs.get_def("formations", k).label), by], 15, Palette.TEXT)
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	l.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	row.add_child(l)
	sheet.add(row)


## 0.45: how someone fights and their nature (the trait chips): a friend's or partner's only (Stances.known).
func _knows_how_they_fight(who) -> bool:
	return Stances.known(world, world.pc_entity(), who)


## 0.64: an unweaving told to the player, from either side.
func _unwove_words(ev: Dictionary) -> String:
	var pc := world.pc_entity()
	var sp := EventText.spell_label(defs, String(ev.data.get("spell", ""))).to_lower()
	var took: bool = int(ev.data.get("took", 0)) > 0
	if int(ev.who[0]) == pc.id:
		var other = world.entities.get(int(ev.who[1])) if ev.who.size() > 1 else null
		var nm: String = other.name if other != null else "their"
		return ("You unweave %s's %s as it forms. %s." if took else "You reach to unweave %s's %s, and it holds. %s.") % [nm, sp, _cap(Magic.cost_words(defs, String(ev.data.get("by", "unweave")), pc))]
	var by = world.entities.get(int(ev.who[0]))
	var bn: String = by.name if by != null else "Someone"
	return ("%s unweaves your %s as it forms: paid for, and nothing comes of it." if took else "%s reaches for your %s, and it holds.") % [bn, sp]


## The Stance sheet (0.9.1): how the character will fight, set ahead of a fight or in one. Each
## intent and method with what it does; the current ones marked; the weapon the method would use.
## 0.80 (the designer, 2026-12-06): there is no fight bar; every way to fight is here. In a fight the
## Stance icon on the top row opens it (the fight waits while it is up). Flee first, in red, then
## Rouse the house while sleepers are in earshot, then the cards, the intents, the methods, the
## formation you lead in.
func _open_stance() -> void:
	if _sleeping or not world.pc_entity().alive:
		return
	_stop_time()
	var pc := world.pc_entity()
	var cur_i: String = pc.stance.get("intent", "defensive")
	var cur_m: String = pc.stance.get("method", "melee")
	var my_card: Dictionary = StanceCards.Cards.of(world, pc)
	sheet.open("Stance · %s" % (String(my_card.name) if not my_card.is_empty() else StanceCards.preset_name(cur_i, cur_m)))
	sheet.note("How %s fights when it comes to it. A fight waits while this is open." % pc.name)
	var gathering := PackedStringArray()   # 0.82: each spell cooling in a fight, and the rounds left
	for sp in Magic.known(pc):
		if Magic.cooling(pc, sp) > 0:
			gathering.append("%s ready in %d round%s" % [EventText.spell_label(defs, sp).to_lower(), Magic.cooling(pc, sp), "" if Magic.cooling(pc, sp) == 1 else "s"])
	if not gathering.is_empty():
		sheet.note("Gathering again: %s." % Words.and_list(gathering), Palette.TEXT)
	var fleeing := cur_i == FLEE_ID and my_card.is_empty()
	# 0.96 (the designer: "we just have predefined cards that work the same as our custom ones"): Flee is
	# the first of the ready-made cards (first: in a fight, running is the urgent one); a hold shows it.
	var flee := sheet.action(("● " if fleeing else "") + _cap(_stance_label("intents", FLEE_ID)), PlainNotes.of(String(defs.get_def("intents", FLEE_ID).get("notes", ""))), true, func(): _flee(),
			_cards().preset_more(FLEE_ID, "melee"), Pictures.stat("intent_" + FLEE_ID))
	flee.name = "FleeRow"   # (0.91, the red audit: ink, not red: running is a choice, not a harm)
	flee.set_meta("preset", FLEE_ID)
	if fleeing:
		Sheet.tint(flee, Palette.HEARTH)
	var sleepers: int = Rouse.sleepers(world, defs, pc).size()
	if sleepers > 0:   # 0.45: a shout that wakes every sleeper of the household within earshot (it was a row on the fight bar)
		sheet.action("Rouse the house (%d asleep)" % sleepers, "A shout that wakes every sleeper of the household within earshot.", true, func():
			sheet.close()
			_rouse())
	_cards().stance_rows(func(): _open_stance())   # 0.75: your own cards first
	_cards().preset_rows(func(): _open_stance())   # 0.96: then the ready-made ones (exactly one card is ever lit)
	if _my_formation(pc) != "":   # 0.67: when you lead a band or a village
		sheet.heading("Formation")
		_formation_rows(func(): _open_stance())
	if Dark.art_of(defs, pc) != "":   # 0.99 (stance_hollow_cast): who pays for your bolts in a fight
		sheet.heading("Bolts paid by")
		var mode: String = Dark.fight_pay(defs, pc)
		var reach: int = Dark.reach(defs, pc)
		for row in [["me", "Me only", "Every bolt is paid from your own needs."],
				["foes", "Foes only", "The hollow art draws each bolt's price from a foe within %d tiles: the one you strike first. A beast pays in its strength. With no foe that close, you fight another way." % reach],
				["foes_me", "Foes first, then me", "A foe within %d tiles pays if there is one; if not, you pay." % reach],
				["foes_any", "Foes first, then anyone", "A foe within %d tiles pays if there is one; if not, whoever is nearest, friend or not." % reach]]:
			var id: String = row[0]
			var sub: String = row[2] + ("" if id == "me" else " Anyone near who sees it thinks far less of you, and the land and you grow hollower.")
			sheet.action(("● " if mode == id else "") + String(row[1]), sub, true, func():
				_command({"type": "hollow_pay", "mode": id})
				_open_stance())
	var uw := Magic.spell_with(defs, pc, "unweave")
	if uw != "":   # 0.64: whether the stance unweaves for you
		sheet.heading("Unweave")
		var on: bool = not pc.ai.has("unweave_off")
		sheet.action(("● Unweave hostile spells: on" if on else "Unweave hostile spells: off"),
				"A spell cast against you or yours within %d tiles is pulled apart as it forms, at its price (%s). Tap to turn it %s." % [
					int(Magic.effect_of(defs, pc, uw).radius), Magic.cost_words(defs, uw, pc), "off" if on else "on"], true, func():
						_command({"type": "unweave_auto", "on": not on})
						_open_stance())
	sheet.fit()   # 0.42.1 (playtest: "the Stance menu… just shows Aggressive and Close"): it took the last sheet's height


## 0.83: the founding card (view/found_card.gd), made once.
func _birth_card() -> BirthCard:
	if birth_ui == null:
		birth_ui = BirthCard.new(self)
	return birth_ui


## 0.84 (dream): the tutorial dream (view/dream_view.gd), made once.
func _dream() -> DreamView:
	if dream_ui == null:
		dream_ui = DreamView.new(self)
	return dream_ui


## 1.0 (inbetween_screens): the five full-screen points shown between "Dream first" and the dream's
## first night (view/between_screens.gd), made once, over everything else on the screen.
func _between() -> BetweenScreens:
	if between_ui == null:
		between_ui = BetweenScreens.new()
		_ui.add_child(between_ui)
		between_ui.build(_insets)
	_ui.move_child(between_ui, _ui.get_child_count() - 1)
	return between_ui


func _between_up() -> bool:
	return between_ui != null and between_ui.visible


## 0.99 (apprentice): after the dream's offer (woken from, or "No, wake now"), and on a load that
## finds it unchosen: the apprenticeship card, when the player's character has one to choose.
func _after_dream() -> void:
	if world == null or _in_dream() or _in_arena():
		return
	var pc := world.pc_entity()
	if pc == null or not Apprentice.due(pc):
		return
	if appr_ui == null:
		appr_ui = ApprenticeCard.new(self)
	appr_ui.open()


## 0.84 (dream): the world on screen is the tutorial dream's (never saved).
func _in_dream() -> bool:
	return dream_ui != null and dream_ui.active()


func _camp_rows() -> CampRows:
	if camp_ui == null:
		camp_ui = CampRows.new(self)
	return camp_ui


func _found_card() -> FoundCard:
	if found_ui == null:
		found_ui = FoundCard.new(self)
	return found_ui


## 0.75: the stance cards' sheets (view/stance_cards.gd), made once.
func _cards() -> StanceCards:
	if cards_ui == null:
		cards_ui = StanceCards.new(self)
	return cards_ui


## 0.67: the formation the player's side fights in, while they lead one (a band, a village, a
## sally): their own choice, Loose until they make one; "" when they lead nobody.
func _my_formation(pc) -> String:
	if pc == null or not pc.alive or not Formations.leads(world, defs, pc):
		return ""
	var k := Formations.formation_of(world, defs, pc)
	return k if k != "" else Formations.LOOSE


## 0.67: the six formations to choose from (pictures), the chosen one lit, its words under them,
## and the legend; a tap sets it (`formation`) and `redraw` lays the sheet out again.
func _formation_rows(redraw: Callable) -> void:
	var pc := world.pc_entity()
	sheet.add(FormationPic.grid(defs, _my_formation(pc), func(id: String):
		_command({"type": "formation", "key": id})
		redraw.call()))
	sheet.add(FormationPic.legend())


## 0.67: in a fight, the formation button (0.80: the Formation icon on the fight's top row): the six, a tap to change it
## (the fight waits while the sheet is up, as for any sheet).
func _open_formation() -> void:
	var pc := world.pc_entity()
	if _sleeping or not pc.alive or _my_formation(pc) == "":
		return
	_stop_time()
	sheet.open("Formation · %s" % String(defs.get_def("formations", _my_formation(pc)).label))
	_formation_rows(func():
		sheet.close()
		hud.toast("%s. Tap Fight." % String(defs.get_def("formations", _my_formation(world.pc_entity())).label), Palette.TEXT, 2.5))
	sheet.fit()


## Asks someone with medicine to treat the character: the request if the simulation has it
## (`ask treat`, which can be declined like any request), else the plain treat command.
func _ask_treatment(who_id: int) -> void:
	var err := _apply({"type": "ask", "of": who_id, "request": "treat"})
	if err.begins_with("unknown request"):
		err = _apply({"type": "treat", "target": who_id})
	if err != "":
		hud.toast(err, Palette.TEXT)
		return
	dirty = true


## Hurt in the Cairn sense: guard down, Strength eaten into, or carrying an injury.
static func _hurt(pc) -> bool:
	return pc.hp < pc.hp_max or int(pc.wounds) > 0 or not pc.injuries.is_empty() or not pc.conditions.is_empty()


## 0.91.1 (playtest: "Permanent injuries prevent me from seeing mood, I think?"): what turns the
## top bar's mood chip into HP. `_hurt` counted any injury, so a lasting one (a limp that set, a
## scar, an eye lost) held the chip on HP for good and a tap on it opened Health, never Mood. Here
## only what is passing or can still be helped counts: the guard or Strength down, a sickness, an
## injury still to be treated in time, or one that heals on its own. The lasting ones stay on the
## Health sheet (and Character); Mood is the chip again.
func _hurt_now(pc) -> bool:
	if pc.hp < pc.hp_max or int(pc.wounds) > 0 or not pc.conditions.is_empty():
		return true
	if pc.injuries.is_empty():
		return false
	for inj in pc.injuries:
		if float(defs.get_def("injuries", String(inj.get("id", ""))).get("heals_after_days", 0.0)) > 0.0:
			return true
	return not Injuries.treatable(world, defs, pc).is_empty()


static func _needs_treatment(pc) -> bool:
	for inj in pc.injuries:
		if not inj.get("treated", false):
			return true
	for c in pc.conditions:
		if not c.get("treated", false):
			return true
	return false


## 0 unhurt; 1 scratched or carrying an untreated injury; 2 guard half gone; 3 guard gone.
static func _hp_severity(pc) -> int:
	if pc.hp <= 0:
		return 3
	if pc.hp * 2 < pc.hp_max:
		return 2
	if pc.hp < pc.hp_max or _needs_treatment(pc):
		return 1
	return 0


## What an injury does, from its effects: "works and walks at 70%, dexterity -2".
static func _injury_effects_words(idef: Dictionary) -> String:
	var bits := PackedStringArray()
	var eff: Dictionary = idef.get("effects", {})
	if eff.has("capacity"):
		bits.append("works and walks at %d%%" % roundi(float(eff.capacity) * 100.0))
	if eff.has("walk"):
		bits.append("walks at %d%%" % roundi(float(eff.walk) * 100.0))
	if eff.has("ranged"):
		bits.append("shoots at %d%%" % roundi(float(eff.ranged) * 100.0))
	for a in eff.get("attribute", {}):
		bits.append("%s %+d" % [String(a), int(eff.attribute[a])])
	return ", ".join(bits)


## Whom the character is fighting: their target, else whoever is on them, else the nearest hostile.
func _foe_words(pc, hostiles: Array) -> String:
	var t = world.entities.get(int(pc.combat.get("target", -1)))
	if t == null:
		for id in world.entity_ids():
			var o = world.entities[id]
			if o.alive and int(o.combat.get("target", -1)) == pc.id:
				t = o
				break
	if t == null and not hostiles.is_empty():
		t = hostiles[0]
	return EventText.who_words(world, t.id) if t != null else "something"


## [[id, label], ...] of a stance kind, in the data's order ([] without that data).
func _stance_rows(kind: String) -> Array:
	var out := []
	for id in defs.listed(kind):
		out.append([id, defs.get_def(kind, id).get("label", id)])
	return out


func _stance_label(kind: String, id: String) -> String:
	return String(defs.get_def(kind, id).get("label", id)).to_lower()


static func _cap(s: String) -> String:
	return s if s.is_empty() else s.substr(0, 1).to_upper() + s.substr(1)


## A config number as words: "2" when whole, else "1.5".
static func _num(x: float) -> String:
	return ("%d" % int(x)) if x == floorf(x) else ("%.1f" % x)


# --- the Do sheet: work, fire, building, the pack and storage --------------------------

## Whether a process is made from what you carry (Craft) rather than taken from the place
## (Do): the data's kind, less the work on a field or with the herd, which belong to where they are.
## 0.43 (playtest: "add small icons inside the existing buttons... make spear should be the
## spear, firebolt should be the firebolt icon, build forge should be a tiny forge icon"):
## the picture for a process's row: what it makes (its first output with an icon), the crop
## for field work (the field beside you, else the crop it sows), the animal for animal
## work, the ruin or site for a search. null when nothing fits (no placeholder).
func _process_icon(pid: String) -> Texture2D:
	var d: Dictionary = defs.get_def("processes", pid)
	if d.has("plants"):
		return Pictures.of(defs, "crop:" + String(d.plants))
	if Farming.is_crop_work(d):
		var f = Farming.field_for(world, defs, world.pc_entity(), d)
		if f != null and not Farming.crop_of(f).is_empty():
			return Pictures.of(defs, "crop:" + String(Farming.crop_of(f).id))
		return Pictures.of(defs, "structure:field")
	if d.has("animal_work"):
		return Pictures.of(defs, "animal:" + String(d.animal_work.animal))
	if bool(d.get("sings_stump", false)):   # 0.95: the young tree it becomes
		return Pictures.of(defs, "structure:young_tree")
	if bool(d.get("searches", false)):
		var r = load("res://sim/systems/ruins.gd").beside(world, defs, world.pc_entity())
		return Pictures.of(defs, "structure:" + String(r.type)) if r != null else null
	if d.has("drill"):   # 0.97 (the designer: "Drill at the yard and shoot at the butts have spade icons"): the skill drilled, a blade or a bow
		var st := Pictures.stat(String(d.get("skill", "")))
		if st != null:
			return st
	if bool(d.get("opens_cairn", false)):   # 0.95: the cairn itself
		return Pictures.of(defs, "structure:cairn")
	if d.has("snare"):   # 0.96: the snare from the pack; the one beside you as it lies (its catch in it; 1.1: a fish trap's likewise)
		var trap := String(d.get("trap", Snares.TYPE))
		if String(d.snare) == "set":
			return UI.icon(defs, String(Snares.KINDS.get(trap, Snares.KINDS[Snares.TYPE]).item))
		var sn = Snares.beside(world, world.pc_entity(), String(d.snare), trap)
		return TileArt.trap(trap, Snares.state(sn) if sn != null else "set")
	for o in d.outputs:
		var t := UI.icon(defs, String(o.item))
		if t != null:
			return t
	return null


## A Talk-sheet request's picture (0.43): the spell, plan, animal or thing asked about; coin
## to trade, food to ask for. null for the asks that are only words (chat, friendship...).
func _request_icon(req: String) -> Texture2D:
	var id := req.get_slice(":", 1)
	match req.get_slice(":", 0):
		"teach_spell":
			return Pictures.of(defs, "spell:" + id)
		"teach_plan":
			return Pictures.of(defs, "structure:" + id)
		"teach_recipe":   # 0.68: the thing the recipe makes
			var outs: Array = defs.get_def("processes", id).get("outputs", [])
			return UI.icon(defs, String(outs[0].item)) if not outs.is_empty() else null
		"buy_animal":
			return Pictures.of(defs, "animal:" + id)
		"knit":
			return Pictures.of(defs, "spell:knit")
		"trade":
			return UI.icon(defs, "coin") if defs.has("items", "coin") else null
		"ask_food":
			for item in ["porridge", "bread", "dried_meat", "berries"]:
				if defs.has("items", item) and UI.icon(defs, item) != null:
					return UI.icon(defs, item)
	return null


## A favour's picture (0.43): food or water for a need, the plan's building, the work's make.
func _favour_icon(what: String) -> Texture2D:
	if what.begins_with("plan:"):
		for pl in world.plans:
			if int(pl.id) == int(what.get_slice(":", 1)):
				return Pictures.of(defs, "structure:" + String(pl.type))
		return null
	if what.begins_with("work:"):
		return _process_icon(what.get_slice(":", 1))
	var prop := String(defs.get_def("needs", what).get("satisfied_by", "")) if defs.has("needs", what) else ""
	for item in {"nutrition": ["porridge", "bread", "dried_meat", "berries"], "hydration": ["water"]}.get(prop, []):
		if defs.has("items", item) and UI.icon(defs, item) != null:
			return UI.icon(defs, item)
	return null


## Working a spell out alone: the glyph of the spell the thoughts lean to, else a plain one.
func _experiment_icon() -> Texture2D:
	return Pictures.glyph(defs, "spell", "experiment")


## The light being carried: its item's icon, or a glimmer's glyph.
func _light_icon(lit: Dictionary) -> Texture2D:
	if String(lit.get("item", "")) != "":
		return UI.icon(defs, String(lit.item))
	return Pictures.of(defs, "spell:" + String(lit.get("spell", ""))) if String(lit.get("spell", "")) != "" else null


func _is_craft(pid: String) -> bool:
	var d: Dictionary = defs.get_def("processes", pid)
	return String(d.get("kind", "")) == "craft" and not Farming.is_crop_work(d) and not d.has("animal_work") and not bool(d.get("tends_planting", false)) and not d.has("sward")   # 0.68: sowing a pen is the spot's work too; 0.57: tending a planting is the spot's work, as a field's is (Craft listed it, wanted or not, folded with its why)


## How many more rounds of a process can be done from here, the one under way included: by
## what's carried for something made, by the unpicked ground in reach for something
## gathered; -1 when nothing limits it (drawing water).
func _rounds_left(pc, pid: String, units := false) -> int:
	var d: Dictionary = defs.get_def("processes", pid)
	var n := -1
	# 0.87 (playtest: "Cooking batches of meat - 3 done, 16 remaining. 3 is the number of runs, 16 is
	# the number of raw materials left... 3 should be the output if 16 is the number of raw materials"):
	# with `units`, a batch process (Work.batch_units: up to `batch` of its first input a round) counts
	# what is left of that first input, as far as the other inputs stretch (a smokehouse's firewood a
	# batch), for the status line's "N done, M remaining" (done: the items made, `_run_done`)
	if units and d.has("batch") and not d.inputs.is_empty():
		var bshelves: Array = _shelves_of(pc) if String(d.get("kind", "")) == "craft" else []
		var per := maxi(1, int(d.inputs[0].qty))
		for i in d.inputs.size():
			var bin: Dictionary = d.inputs[i]
			var bhave := Inventory.count(pc.inventory, String(bin.item))
			for sh in bshelves:
				bhave += Inventory.count(sh.storage, String(bin.item))
			var units_of: int = bhave if i == 0 else int(floor(float(bhave) * per / maxf(1.0, float(bin.qty))))
			n = units_of if n < 0 else mini(n, units_of)
		if bool(d.get("full_batch", false)):
			n = n / int(d.batch) * int(d.batch)   # 0.95 (salting): only whole batches are left to do
		return n
	# 0.34 (playtest: spears from the hut store said "0 remaining"): a craft draws on the home
	# store beside you too (Work.home_store_beside), so count it.
	# 0.60 (playtest: "0 remaining but it just keeps going"): every store of yours beside you, as
	# Work.check and Work._complete draw on (0.58); the first alone missed the loom's thread.
	var shelves: Array = _shelves_of(pc) if String(d.get("kind", "")) == "craft" else []
	for inp in d.inputs:
		var have := Inventory.count(pc.inventory, inp.item)
		for sh in shelves:
			have += Inventory.count(sh.storage, inp.item)
		var can: int = have / int(inp.qty)
		n = can if n < 0 else mini(n, can)
	var req: Dictionary = d.get("requires", {})
	if d.has("depletes_source") and req.has("terrain_tag"):
		var spots := 0
		for off in Work.AROUND:
			var p: Vector2i = pc.pos + off
			if Work.source_ok(world, req, p, pid):   # 0.57 (playtest: cuttings "said '5 remaining', then the bush was picked bare after one"): the ground Work.check takes from, `standing` and `felled` and all
				spots += 1
		n = spots if n < 0 else mini(n, spots)
	return n


## 0.87 (playtest: "3 is the number of runs... 3 should be the output... So it should be 22 done 16
## remaining"): the status line's "done" is what the run in hand has made, the process's own outputs
## (cooked meat, berries gathered: not a find beside them), counted from its "made" events as they are
## told. Rounds that make nothing of their outputs (a burial, a search's finds) count one each.
## `_run_made` [the work action (that very Dictionary), items]: a new run starts it again; a run this
## screen didn't see begin (a world loaded mid-run) starts from its rounds.
var _run_made := [null, 0]

func _run_done(pc) -> int:
	if pc.action == null or not is_same(_run_made[0], pc.action):
		_run_made = [pc.action, int(pc.action.get("done", 0)) if pc.action != null else 0]
	return int(_run_made[1])


func _count_made(pc, ev: Dictionary) -> void:
	if pc.action == null or not (pc.action is Dictionary) or String(pc.action.get("type", "")) != "work":
		return
	var pid := String(ev.data.get("process", ""))
	if pid != String(pc.action.get("process", "")):
		return
	if not is_same(_run_made[0], pc.action):   # (a run not seen yet: its rounds before this one, this one counted below)
		_run_made = [pc.action, maxi(0, int(pc.action.get("done", 0)) - 1)]
	var made: Dictionary = ev.data.get("made", {})
	var n := 0
	for o in defs.get_def("processes", pid).get("outputs", []):
		n += int(made.get(String(o.item), 0))
	_run_made[1] = int(_run_made[1]) + (n if n > 0 else 1)


## A row for each [process, why not] pair: what it makes, how long, and a tap to take it up.
const TIRED_CRAFT := "Tired: crafted items likely plain"   # 0.86: the designer's words


## 0.96: the warning in the word for what holds them back ("Sick: crafted items likely plain");
## tired, the designer's words as they were (TIRED_CRAFT).
func unfit_craft(pc) -> String:
	return TIRED_CRAFT.replace("Tired", Quality.unfit_word(defs, pc))

## 0.95 (the designer: "the Do menu takes about a second to open"): what a row reads that is the same
## for every row of one opening (the workshop's pace by skill, the stores beside you, a made thing's
## gear words, its tools line, its recipe line), kept while the world's time, the player's tile,
## pack, action and the structures are what they were: the same rows, worked out once.
var _row_memo := {}
var _row_key := []

func _row_cache() -> Dictionary:
	var pc := world.pc_entity()
	var key := [world, world.time, pc.pos, pc.inventory.hash(), str(pc.action).hash(), world.structures.size(), world.structures_gen, pc.ai.get("tool", ""), pc.skills.hash(), world.events.size(), world.plans.size()]   # (0.99: a plan laid beside you)
	if key != _row_key:
		_row_key = key
		_row_memo = {}
	return _row_memo


static var row_memo := true   # (for the checks: off works every row out afresh)

func _memo(k: String, f: Callable):
	if not row_memo:
		return f.call()
	var c := _row_cache()
	if not c.has(k):
		c[k] = f.call()
	return c[k]


## ...and what depends only on the pack (and what is worn and held) and the definitions, kept across
## time: a made thing's chips and gear words, a process's tools line and recipe line. (Not the pace
## or anything about the ground: those are `_memo`'s.)
var _pack_memo := {}
var _pack_key := []

func _pmemo(k: String, f: Callable):
	if not row_memo:
		return f.call()
	var pc := world.pc_entity()
	var key := [world, defs, pc.id, pc.inventory.hash(), str(pc.ai.get("wear", "")).hash(), str(pc.ai.get("hand", "")).hash(), pc.ai.get("tool", ""), pc.ai.has("armed_up"), str(pc.stance).hash(), pc.attributes.hash(), pc.spells.hash()]
	if key != _pack_key:
		_pack_key = key
		_pack_memo = {}
	if not _pack_memo.has(k):
		_pack_memo[k] = f.call()
	return _pack_memo[k]


func _pace_of(pc, d: Dictionary) -> float:
	return _memo("pace:%s:%s" % [String(d.get("kind", "")), String(d.get("skill", ""))], func(): return Work.workshop_pace(world, defs, pc, d))


func _shelves_of(pc) -> Array:
	return _memo("shelves", func(): return Work.home_stores_beside(world, defs, pc))


func _work_rows(opts: Array) -> void:
	var pc := world.pc_entity()
	for o in opts:
		var d: Dictionary = defs.get_def("processes", o[0])
		var outs := []
		var hand: float = Work.yield_mult(defs, pc, d) * Work.aided(defs, pc, d, "yield_mult") if not Work.curve_of(defs, d).is_empty() else 1.0   # 0.60: a gathering, as it yields in your hands
		for out in d.outputs:
			outs.append(defs.count_words(String(out.item), maxi(1, roundi(float(out.qty) * hand))))
		var pid: String = o[0]
		var rounds := _rounds_left(pc, pid)
		var by: String = " at your %s" % String(defs.get_def("skills", String(d.skill)).label).to_lower() if not Work.curve_of(defs, d).is_empty() else ""   # 0.60
		var sub: String = o[1] if o[1] != "" else "Makes about %s%s. Keeps going until you stop it or it can't%s." % [Work.list_words(outs), by,
				"" if rounds < 0 else (": enough here for %d" % rounds)]
		var crop_work := Farming.is_crop_work(d)  # slice 4: one round on the field, described from its crop
		if crop_work and o[1] == "":
			sub = Farming.describe(world, defs, pid, pc)
			var field = Farming.field_for(world, defs, pc, d)
			sub += Farming.which_words(world, defs, pc, field)   # 0.57: which field, when it isn't the one underfoot
			if field != null and Kindness.others_field(world, pc, field) != "":  # 0.20
				sub += " This is %s's field: the work is a hand lent%s." % [String(world.map.place_at(Vector2i(field.pos[0], field.pos[1])).get("label", "someone else")),
						", and the harvest goes to their store" if String(d.get("crop_work", "")) == "harvest" else ""]
		var animal_work: bool = d.has("animal_work")  # slice 5: described from the herd within reach; one round
		if animal_work and o[1] == "":
			sub = Livestock.describe(world, defs, pid, pc)
		var once: bool = (crop_work and String(d.get("crop_work", "")) != "tend") or animal_work   # 0.57: tending goes on to the next field that wants it (0.63: every craft repeats, gear too: playtest: "sometimes I want to make stacks of weapons and clothes to sell as trade goods")
		if bool(d.get("tends_planting", false)) and o[1] == "":
			sub = Saplings.tend_words(world, defs, pc)   # 0.57: which planting, and how it stands (it said "Makes about .")
		if d.has("sward") and o[1] == "":
			sub = Sward.sow_words(world, defs)   # 0.68: which ground, how long, how it spreads (it said "Makes about .")
		if d.get("sings_tree", false) and o[1] != Oaksong.TREE_WHY:   # 0.95: the song takes the tree (systems/oaksong.gd)
			sub += " Sung from a living tree, which is left standing." if d.get("tree_stands", false) else " Sung beside a living tree, which becomes a sapling to tend: tend it and the woods grow back."   # (0.98: a lantern-staff takes no tree)
		sub += ToolWords.words(defs, pc, pid, o[1])   # 0.43: what the axe (or a knife) is for, where it matters
		var gear: Dictionary = _pmemo("gear:" + pid, func(): return _gear_gist(d))   # 0.61 (playtest: "no idea what's good and what's just chewing through mats")
		if not gear.is_empty():
			sub += " " + String(gear.sentence)   # (0.65: the chips say it on the row; the card says it in words)
		# 0.65 (playtest: "Cast, craft and build buttons carry all the info on the button itself"): one
		# compact row, [picture] "Craft club" "1hr" [melee][damage]d8, its why (if any) under it.
		var words: String = _row_words(String(d.label)) if _is_craft(pid) else String(d.label)   # (the spot's work keeps its words: "Tend the field")
		# 0.68 (playtest): the held card names every tool that speeds it, with a round's time in its hands
		var pace := _pace_of(pc, d)
		var tools_line: String = _pmemo("tools:%s:%s" % [pid, pace], func(): return ToolWords.tools_line(defs, pc, pid, float(d.labour_minutes) / pace, func(m): return _duration(int(m))))
		# 0.82 (the designer: "things you can't make show the missing inputs as icon + number (red)
		# inside the button, not 'Needs 2 thatch' text"): what is short, a picture and how many it
		# takes, red, first on the row; the "Needs ..." words go (the card keeps them)
		var short: Array = _missing_chips(pc, d) if o[1] != "" else []
		if o[1] == "" and green_bare(pc, pid):   # 0.95: a follower of the Green, the ground here worked bare: a red chip, and the card says why
			short.append({"icon": GodArt.card("green"), "text": "Bare", "tone": "bad"})
			sub += " The ground here is worked bare: a round here breaks %s taboo (a run stops before it)." % Gods.name_of(defs, "green")
		var spec := {"icon": _process_icon(pid), "words": words,
				"time": _duration(roundi(float(d.labour_minutes) * Work.aided(defs, pc, d, "labour_mult") / _pace_of(pc, d))),
				"chips": short + (_pmemo("chips:" + pid, func(): return _work_chips(pc, d, outs)) if not d.has("plants") and Work.curve_of(defs, d).is_empty() else _work_chips(pc, d, outs)), "enabled": o[1] == "", "sub": sub, "more": "Takes %s.%s" % [_pmemo("recipe:" + pid, func(): return _recipe_line(d)), ("\n" + tools_line) if tools_line != "" else ""],
				"act": func(): _start_work(pid, not once)}
		if not short.is_empty() and String(o[1]).begins_with("Needs ") and String(o[1]).contains("(have "):
			spec["why"] = ""   # (the red pictures say it)
		sheet.compact(spec)


## 0.95: whether a round of `pid` where you stand would break the Green's taboo (Gods.bare_at), for
## its row's warning. Only a follower of the Green, and only a gathering of the wild land.
func green_bare(pc, pid: String) -> bool:
	if Gods.of(pc) != "green" or not Work.Land.wild(defs, pid):
		return false
	return Gods.bare_at(world, defs, pc, pid, Work.check(world, defs, pc, pid).source)


## A run of work begun from the Do or Craft rows: the sheet away and time running. 0.86 (the designer:
## not on the rows): a run of gear-making begun below full capacity says so once, on the play screen,
## as it starts (the chance of good and fine work falls: Quality.state_mult); its rounds say nothing.
var tired_warned := 0   # (for the checks)

func _start_work(pid: String, repeat: bool) -> void:
	if not _command({"type": "work", "process": pid, "repeat": repeat}):
		return
	sheet.close()
	_begin()
	var pc := world.pc_entity()
	if Quality.makes_gear(defs, defs.get_def("processes", pid)) and not Quality.fit(defs, pc):
		tired_warned += 1
		hud.toast(unfit_craft(pc), Palette.WHY, 2.5)


## 0.82: a work's inputs not at hand (carried, or on your own shelves beside you, as Work.check
## counts them), as chips: the thing's picture and how many the work takes, red (0.96: and the rest green).
func _missing_chips(pc, d: Dictionary) -> Array:
	var shelves: Array = _shelves_of(pc) if String(d.get("kind", "")) == "craft" and _memo("shelf", func(): return Work.home_store_beside(world, defs, pc)) != null else []
	# 0.96 (the designer: "buttons with missing resources show both the missing ones and the ones you
	# have, had ones in green", e.g. a tent's poles and linen): with anything short, every input, the
	# short ones red, the ones at hand green; nothing short, nothing (the row's chips are what it makes)
	var out := []
	var short := false
	for inp in d.get("inputs", []):
		var have := Inventory.count(pc.inventory, String(inp.item))
		for sh in shelves:
			have += Inventory.count(sh.storage, String(inp.item))
		var c := {"icon": UI.icon(defs, String(inp.item)), "text": str(int(inp.qty)), "tone": "good"}
		if have < int(inp.qty):
			c["tone"] = "bad"
			c["missing"] = String(inp.item)
			short = true
		out.append(c)
	return out if short else []


## 0.65 (playtest: "Craft words: 'Make a club' -> 'Craft club'"): a craft row's verb and thing, short:
## "Make" is "Craft", and the article after the verb goes ("Sew a hide cloak" -> "Sew hide cloak").
static func _row_words(label: String) -> String:
	var verb := label.get_slice(" ", 0)
	var rest := label.substr(verb.length()).strip_edges()
	for art in ["a ", "an ", "the "]:
		if rest.begins_with(art):
			rest = rest.substr(art.length())
			break
	if verb == "Make":
		verb = "Craft"
	return (verb + " " + rest).strip_edges()


## 0.65: a work row's chips: what it makes, as that thing's stats (view/item_chips.gd), with how
## many a round when more than one.
func _work_chips(pc, d: Dictionary, _outs: Array) -> Array:
	var out := []
	if d.has("plants"):   # 0.70 (systems/soil.gd): the ground, as a number on the button
		var f = Farming.field_for(world, defs, pc, d)
		if f != null and Soil.level(f) < Soil.FULL:
			var share := Soil.factor(defs, f, String(d.plants))
			out.append({"text": "%d%%" % roundi(share * 100.0), "tone": "bad" if share < 0.8 else ""})
		return out
	if d.has("sung"):   # 0.95: a song's rest, red, as a spell's price
		out.append(ItemChips.cost("rest", Oaksong.rest_cost(world, defs, pc, d)))
		var sc: Array = Oaksong.second_cost(world, defs, pc, d)   # 0.99 (oaksong_cost): and the song's second need
		if not sc.is_empty():
			out.append(ItemChips.cost(String(sc[0]), float(sc[1])))
	var outputs: Array = d.get("outputs", [])
	if outputs.is_empty():
		return out
	var first: Dictionary = outputs[0]
	var n := int(first.get("qty", 1))
	if not Work.curve_of(defs, d).is_empty():   # a gathering: about how many, in your hands
		var hand: float = Work.yield_mult(defs, pc, d) * Work.aided(defs, pc, d, "yield_mult")
		n = maxi(1, roundi(float(first.qty) * hand))
	if n > 1:
		out.append({"text": "×%d" % n, "tone": ""})
	out.append_array(ItemChips.of(defs, pc, String(first.item)))
	return out


## 0.61: a process whose output is gear: {line, sentence, colour} for its row ({} otherwise): the
## first output that is clothing, a weapon, a light or a tool (GearWords), against what's worn.
func _gear_gist(d: Dictionary) -> Dictionary:
	var pc := world.pc_entity()
	for out in d.get("outputs", []):
		var g: Dictionary = GearWords.of(defs, pc, String(out.item))
		if String(g.stats) != "":
			return {"line": GearWords.line(defs, pc, String(out.item)), "sentence": GearWords.sentence(defs, pc, String(out.item)),
					"colour": {"up": Palette.GOOD, "down": Palette.DANGER, "mixed": Palette.HEARTH}.get(String(g.tone), Palette.MUTED)}
	return {}


## 0.32+ (playtest: "don't need a Craft button now we have Do > Craft... I keep having to
## chase people across the map"): People lists everyone in sight, nearest first, with how far
## and which way and roughly what they're about; a tap opens their sheet (where they can be
## called over).
const PEOPLE_SIGHT := 40

func _open_people() -> void:
	if _sleeping or not world.pc_entity().alive:
		return
	_stop_time()
	var pc := world.pc_entity()
	sheet.open("People about")
	_people_tabs("about")
	var near := []
	for id in world.entity_ids():
		var e = world.entities[id]
		if e.kind != "person" or not e.alive or id == pc.id or e.pos == null or e.tier != 1:
			continue
		var d: int = Combat.dist(e.pos, pc.pos)
		if d <= PEOPLE_SIGHT:
			near.append([d, e])
	near.sort_custom(func(a, b): return a[0] < b[0])
	if near.is_empty():
		sheet.note("Nobody within sight.")
	for row in near:
		var e = row[0 + 1]
		var d: int = row[0]
		var who_id: int = e.id
		var regard: float = Social.opinion(world, e.id, pc.id)
		var line: String = _insight(e, regard)[0][0]
		sheet.next_nav = true   # 0.51.1: the button opens a page
		# 0.62 (playtest: "Let's add tiny regard bars to 'Talk' so I can see who likes me"): the same
		# bar as their own sheet's Regard, small, under the line
		sheet.next_balance = [regard / 100.0, _regard_colour(regard), [Requests.FRIEND_OPINION / 100.0]]
		sheet.row("%s · %s\n%s" % [e.name, "beside you" if d <= 1 else "%d tiles %s" % [d, _compass(e.pos - pc.pos)], line], "Talk", func():
			_open_talk(world.entities[who_id]), Palette.TEXT, Callable(), map_view.picture_of(e.id))
	sheet.fit()



# --- 0.50: who could use a hand (sim/systems/sight.gd, asks.gd) ---------------------------------------

## The two tabs over the Talk sheet: who's about, and who could use a hand.
## 0.63 (playtest: switching About -> Need you, the shorter sheet moved the tab row down ~230 px
## under the thumb): both tabs hold one height, as Do's do (Sheet.hold_height).
const TALK_SHEET_FRAC := 1.0   # 0.92.1 (the designer: tabbed sheets full height, as Talk's own sheet): up to the top bar

func _people_tabs(which: String) -> void:
	sheet.hold_height(TALK_SHEET_FRAC)
	var tabs := HBoxContainer.new()
	tabs.add_theme_constant_override("separation", 6)
	var n := _sight_count()
	var band = Trip.band_of(world, world.pc_entity())   # 0.67: your band (sim/systems/trip.gd)
	var bn: int = Trip.people(world, band).size() - 1 if band != null else 0
	for t in [["about", "About"], ["need", "Need you" + ((" (%d)" % n) if n > 0 else "")], ["band", "Band" + ((" (%d)" % bn) if bn > 0 else "")]]:
		var tab: String = t[0]
		var b := UI.button(t[1], func(): _open_people() if tab == "about" else (_open_need_you() if tab == "need" else _open_band()))
		b.toggle_mode = true
		b.set_pressed_no_signal(which == tab)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.clip_text = true   # 1.2.2 (pack_tabs_fit): a tab's words never widen the sheet
		b.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		tabs.add_child(b)
	sheet.add(tabs)
	_petition_row()
	_offer_row()


## 0.72.1 (playtest: "Move petitions to Talk, not the main menu"): a waiting petition (an ask for
## help, a call to arms, a band's demand, a plea) heads every Talk tab, over any offer: who brings
## it, the hours it waits, and a tap to answer it on its own sheet. The Talk button on the map's
## screen is in the hearth's colour while one waits (hud.mark_talk), as the menu's button was.
func _petition_row() -> void:
	var pc := world.pc_entity()
	if not pc.ai.has("petition"):
		return
	var p: Dictionary = pc.ai.petition
	var kind := String(p.get("kind", ""))
	var from = world.entities.get(int(p.get("from", -1)))
	var who := String(p.get("nm", from.name if from != null else "Someone"))
	var words := "A call to arms" if Defend.owns(kind) else ("%s asks for your help" if Asks.owns(kind) else "%s has a petition") % _cap(who)
	var h: int = maxi(0, (int(p.get("until", world.time)) - world.time) / Clock.HOUR)
	var passed: String = Petitions.stale(world, defs, p)
	var b: Button = sheet.compact({"icon": Pictures.stat("melee") if Defend.owns(kind) else (Pictures.figure(world, defs, from) if from != null else Pictures.stat("people")),
			"words": words, "chips": [{"id": "time", "text": "%dh" % h, "tone": "bad" if h < 6 else ""}, {"text": "Answer", "tone": "good"}],
			"sub": ("%s Nothing owed either way." % passed) if passed != "" else ("Waits %s; " % Petitions.left_words(world, p)) + (Petitions.lapse_words(p).to_lower().trim_suffix(".").replace("leave it unanswered and ", "left unanswered, ") + "." if Petitions.lapse_words(p) != "" else "left unanswered, that's a refusal."),
			"act": func(): _open_petition(true)})
	b.set_meta("petition_row", true)


## 0.69.1 (playtest: "offers that arrive while asleep land in the main menu. Move them to the Talk
## menu"): a waiting offer (one made while you slept, or put by) heads every Talk tab: the one
## offering, what, and a tap to answer it.
func _offer_row() -> void:
	var pc := world.pc_entity()
	if not pc.ai.has("offer"):
		return
	var o: Dictionary = pc.ai.offer
	var from = world.entities.get(int(o.get("from", -1)))
	var b: Button = sheet.compact({"icon": Pictures.figure(world, defs, from) if from != null else Pictures.stat("people"),
			"words": "%s has an offer" % (from.name if from != null else "Someone"), "chips": [{"text": "Answer", "tone": "good"}],
			"sub": Offers.words(world, defs, o), "act": func(): _open_offer(true)})
	b.set_meta("offer_row", true)


var _sight_cache := []        # [world instance, game hour, cases]: the reading, worked out at most once a game hour
var _sight_marked := {}       # person id -> true: those marked on the map (you could help)
var _sight_marked_at := -1


## The player's reading (Sight.cases), at most once a game hour unless `fresh` (a sheet opening).
var _last_morning := ""   # 0.50: the last morning line said (view only)


func _sight_reading(fresh := false) -> Array:
	var hour: int = world.time / Clock.HOUR
	if fresh or _sight_cache.size() != 3 or _sight_cache[0] != world.get_instance_id() or int(_sight_cache[1]) != hour:
		_sight_cache = [world.get_instance_id(), hour, Sight.cases(world, defs, world.pc_entity())]
	return _sight_cache[2]


func _sight_count() -> int:
	var n := 0
	for g in Sight.top(Sight.helpful(_sight_reading())):   # 0.62: only those you could do something for
		n += g.cases.size()
	return n


## Who needs you: the households (or places) that matter most, a line each person, best first;
## what you could do, and a Talk button for those in sight. Your pledge at the top.
func _open_need_you() -> void:
	if _sleeping or not world.pc_entity().alive:
		return
	_stop_time()
	var pc := world.pc_entity()
	sheet.open("Who needs you")
	_sight_reading(true)   # 0.62: the tab's count from this reading, not the hour's last (it lagged a sheet behind)
	_people_tabs("need")
	var pl: Dictionary = pc.ai.get("pledge", {})
	if not pl.is_empty():
		sheet.note(Asks.pledge_words(world, defs, pl), Palette.HEARTH)
	# 0.62 (playtest: "Don't display something in 'Need' unless I can actually do something"): only
	# the cases you could do something about; the others are one muted line.
	var reading: Array = _sight_reading(true)
	var groups: Array = Sight.top(Sight.helpful(reading))
	var others: int = Sight.left_unhelped(reading)
	if groups.is_empty():
		sheet.note("Nobody you know of needs anything you could give just now.", Palette.MUTED)
	for g in groups:
		sheet.heading(SightText.group_head(world, g, pc))
		for c in g.cases:
			var col: Color = Palette.DANGER if int(c.get("deadly", 0)) == 1 else (Palette.GOOD if float(c.can) >= Sight.ABLE else Palette.TEXT)
			var e = world.entities.get(int(c.get("who", -1)))
			var line := SightText.case_line(world, defs, c)
			if e != null and e.tier == 1 and e.pos != null and Combat.dist(e.pos, pc.pos) <= PEOPLE_SIGHT:
				var who_id: int = e.id
				sheet.next_nav = true   # 0.51.1: the button opens a page
				sheet.row(line, "Talk", func(): _open_talk(world.entities[who_id]), col, Callable(), Pictures.figure(world, defs, e))
				_need_treat_row(pc, e)   # 0.91.1: Treat, here as on their Talk sheet
			else:
				sheet.note(line, col, Pictures.figure(world, defs, e) if e != null else null)
		if int(g.get("more", 0)) > 0:
			sheet.note("and %d more there" % int(g.more), Palette.MUTED)
	if Sight.left_out(groups) > 0:
		sheet.note("%d more households have troubles of their own." % Sight.left_out(groups), Palette.MUTED)
	if others > 0:
		var who_else: String = ("One other" if not groups.is_empty() else "One person") if others == 1 else ("%d others" if not groups.is_empty() else "%d people") % others
		sheet.note("%s you know of %s poorly or short, but there's nothing you could do for them now." % [who_else, "is" if others == 1 else "are"], Palette.MUTED)
	var med := Sight.medicine(defs, pc)
	sheet.more("How you come to know", "Who needs you", "Your household, your friends and kin, anyone in sight, anyone who thinks well of you or you of them, and anything someone has told you of (News). " +
			("With medicine you hear of the sick within about %d tiles, and see the first signs in anyone you know of. " % (Sight.HEALER_REACH + int(Sight.HEALER_REACH_PER * med)) if med >= Sight.MED_EARLY else "Learn medicine to notice the first signs of sickness, and to hear of the sick further off. ") +
			("From medicine %d you see how long is left to treat; from %d, those at risk before it shows; from %d, whether it will kill. " % [int(Sight.MED_DETAIL), int(Sight.MED_RISK), int(Sight.MED_GRAVE)]) +
			"Green is something you can do now; red is someone who may die. People who need what their own household can't give ask whoever could: the better they think of you and the more you can do, the more often it's you.")
	sheet.fit()


## 0.91.1 (playtest: "Villagers can treat coughing but I can't?"): Talk → About has always had "Treat
## <name>" for someone with a sickness or a hurt still to be treated in time, but it was found only
## by opening their Talk sheet. Who needs you now carries the same row under their line, for those
## you could treat (medicine, and something treatable): beside them it treats them there and then;
## further off it waits in the sheet's "Can't do now" fold, "Walk over first".
func _can_treat_them(pc, who) -> bool:
	return who != pc and float(pc.skills.get("medicine", 0.0)) >= 1.0 and _needs_treatment(who) and _in_time_to_treat(pc, who)


## 0.91.1: whether `healer` is in time to treat anything of `who`'s, by the window the treatment itself
## uses (Disease.treatable_by: an infirmary by either of them, a fitting dose in the healer's pack).
func _in_time_to_treat(healer, who) -> bool:
	return not Injuries.treatable(world, defs, who).is_empty() or not Disease.treatable_by(world, defs, healer, who).is_empty()


## 0.91.1: why it's too late, and what still helps.
func _too_late_words(who) -> String:
	var late := PackedStringArray()
	for c in who.conditions:
		if not c.get("treated", false):
			late.append(String(defs.get_def("diseases", c.id).get("label", c.id)).to_lower())
	if late.is_empty():
		return "Too late to treat: the hurt has set. A Knit can still see to it."
	return "Too late to treat: %s has run too far. A cordial or a draught can still help it break." % ", ".join(late)


func _need_treat_row(pc, who) -> void:
	if not _can_treat_them(pc, who):
		return
	var t_id: int = who.id
	var near: bool = who.pos != null and pc.pos != null and Vector2(who.pos - pc.pos).length() <= 1.5
	var theirs: bool = Places.home_id(world, who) != Places.home_id(world, pc)
	sheet.action("Treat %s" % who.name, ("In time, it passes.%s" % (" They'll be grateful." if theirs else "")) if near else "Walk over first.", near, func():
		var err := _apply({"type": "treat", "target": t_id})
		if err != "":
			hud.toast(err, Palette.TEXT)
		else:
			dirty = true
			hud.toast("You treat %s." % world.entities[t_id].name, Palette.GOOD, 3.0)
		_open_need_you())


## Marks on the map for those you could help (once a game hour): the sick and hurt only once you
## know some medicine, anyone else when you carry what would help.
func _sight_marks() -> void:
	var hour: int = world.time / Clock.HOUR
	if hour == _sight_marked_at:
		return
	_sight_marked_at = hour
	map_view.refresh_names()   # 0.64: names that changed since they were drawn (a stray taken in, a kitten grown)
	var marks := {}
	var pc := world.pc_entity()
	for c in Sight.cases(world, defs, pc, true):   # (the bubble's people only: cheap)
		var id := int(c.get("who", -1))
		if id < 0 or not Sight.helps(c):   # 0.62: the same test as Need you's
			continue
		marks[id] = 2 if int(c.get("deadly", 0)) == 1 else 1
	if marks != _sight_marked:
		_sight_marked = marks
		map_view.need_marks = marks


## 0.31+ (playtest: "split Do into submenus... if I can't do something, don't show it; I like
## the collapsed can't-do-yet groups"): Do, Craft, Magic and Build are tabs of one sheet
## (Magic only for someone who knows a spell or the skill). One tap opens the tab you want;
## within a tab, what can be done now is listed under its skill, and what can't yet is
## folded under its skill, so a fold says what to go and get, do or wait for.
const DO_SHEET_FRAC := 1.0   # 0.59: the Do sheet's list, a share of the screen, on every tab and every opening (0.92.1: the whole screen up to the top bar, as every tabbed sheet)

func _do_tabs(which: String) -> void:
	var pc := world.pc_entity()
	sheet.hold_height(DO_SHEET_FRAC)   # every tab the same height, so the tabs don't jump (0.59: and every opening, from the first frame)
	sheet.terse = true     # 0.43: rows are their titles (and pictures); what they say is held for
	var tabs := HBoxContainer.new()
	tabs.add_theme_constant_override("separation", 6)
	# 0.65 (playtest): no Now tab; Magic is Cast, a verb like Craft and Build. Do reopens on the tab last used.
	_do_last = which
	# 0.66.1 (playtest: "if there isn't anything, don't show the Here menu at all... Default to
	# Craft if there's nothing in Here"): Here is a tab only while it has a row to show
	var list := [["here", "Here", _open_do]] if which == "here" or _here_any() else []
	list.append(["craft", "Craft", _open_craft])
	if _has_cast_tab(pc):   # (0.95: an oaksinger too)
		list.append(["magic", "Cast", _open_magic])
	list.append(["build", "Build", _open_build_list])
	for t in list:
		var b := UI.button(t[1], t[2])
		b.toggle_mode = true
		b.set_pressed_no_signal(which == t[0])
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.clip_text = true
		tabs.add_child(b)
	sheet.add(tabs)


## 0.65 (playtest: "Do opens on Here the first time only, then reopens on the last tab used"):
## the tab is remembered for the session, not saved.
var _do_last := ""

func _open_do_menu() -> void:
	var pc = world.pc_entity() if world != null else null
	match _do_last:
		"craft":
			_open_craft()
		"magic":
			if pc != null and _has_cast_tab(pc):
				_open_magic()
			else:
				_open_do()
		"build":
			_open_build_list()
		_:
			_open_do()


## Work options under a heading per skill: ready ones listed, the rest folded per skill.
func _by_skill(ready: Array, not_yet: Array, fold_words: String, fold_key: String) -> void:
	var groups := {}
	var order := []
	for o in ready + not_yet:
		var sk := String(defs.get_def("processes", o[0]).get("skill", ""))
		if not groups.has(sk):
			groups[sk] = [[], []]
			order.append(sk)
		groups[sk][0 if o[1] == "" else 1].append(o)
	order.sort_custom(func(a, b):   # skills with something to do now first
		var ra: bool = not groups[a][0].is_empty()
		var rb: bool = not groups[b][0].is_empty()
		return ra and not rb or (ra == rb and String(a) < String(b)))
	for sk in order:
		var label: String = String(defs.get_def("skills", sk).get("label", sk)) if sk != "" and defs.has("skills", sk) else "Other"
		var g: Array = groups[sk]
		if not g[0].is_empty():
			sheet.heading(label)
			_work_rows(g[0])
		if not g[1].is_empty():
			# 0.91: a red fold, at the sheet's foot (Sheet._cant_to_foot): away from its heading, so it names its skill
			sheet.begin_fold("%s: %s (%d)" % [label, fold_words, g[1].size()], "%s:%s" % [fold_key, sk], false, true)
			_work_rows(g[1])
			sheet.end_fold()


## Magic: the spells known (cast), the dark art's way, and working a spell out alone.
func _open_magic() -> void:
	if _sleeping or not world.pc_entity().alive:
		return
	_stop_time()
	sheet.open("Cast")
	_do_tabs("magic")
	_magic_rows()
	sheet.fit()


## 0.65 (phase 2; playtest: "Our UI is A) very verbose... B) lots of screen-wide buttons"): the
## Cast tab, every row compact: [picture] "Hearthglow" [food]−20 "Warmth +12°C 4hr", the price red
## and what it does green (view/item_chips.gd `spell_costs`, `spell_effect`); what the row used to
## say under it is in the card a hold shows. What can be cast first (each spell, a mend for those
## beside you, Experiment, the bolts, imbuing, enchanting, the dark art), then everything that can't
## be cast right now in one fold, "Can't cast right now", as Craft's "Can't make yet".
## `_cant` gathers the greyed rows (Callables that draw one) while the rest are drawn.
var _cant: Array = []

func _magic_rows() -> void:
	var pc := world.pc_entity()
	_cant = []
	if pc.spells.is_empty() and pc.skills.has(Magic.SKILL):   # (0.95: an oaksinger without magic has the Cast tab for the songs)
		sheet.more("No spells learned yet", "Magic", "You have learned no spells yet. A friend who knows magic can teach you one, or you can work one out alone with Experiment: the first is the hardest.%s" % (
				" Tend the land you know already: anyone who knows magic does." if not Magic.innate(defs, pc).is_empty() else ""))
	if not pc.spells.is_empty() or not Magic.known_utility(defs, pc).is_empty():   # 0.58: magic known, nothing learned: Tend the land
		_cast_rows(pc)
	# 0.43: Ward, Experiment, then what can't be cast (the player's order). 0.34: one button; what
	# you lack steers which spell you reach for (Magic.experiment_pick).
	_spell_scroll_rows(pc)   # 0.91.1: spell scrolls carried, to read
	if pc.skills.has(Magic.SKILL) and not Magic.experiment_open(defs, pc).is_empty():   # 0.46.1: a first spell, alone, too
		var why_open := Magic.experiment_open_refusal(world, defs, pc)
		var spec := {"icon": _experiment_icon(), "words": "Experiment", "time": _duration(Magic.EXPERIMENT_HOURS * 60),
				"chips": [{"text": "%d%%" % Magic.experiment_percent(defs, pc), "tone": ""}], "enabled": why_open == "",
				"sub": ("%s %s" % [why_open, Magic.experiment_open_words(defs, pc)]).strip_edges(),
				"act": func():
					if _command({"type": "experiment"}):
						sheet.close()
						_begin()
					else:
						_open_magic()}
		_spell_row(spec)
	_song_rows(pc)   # 0.95: Oaksinging
	if not pc.spells.is_empty():
		_bolt_rows(pc)
		_imbue_rows()   # 0.58: a staff or idol carried, imbued for a spell you know
		_enchant_rows()   # 0.64: an enchantment you know, on each thing you carry that takes it
		_dark_rows(pc)
		# 0.65 (playtest): no "The way on" fold on Cast. The dark spells are sought only by name,
		# knowing what the seeking costs.
		var tries := Magic.experimentable(defs, pc).filter(func(sp): return defs.get_def("spells", sp).get("requires_art", false))
		if not tries.is_empty() and pc.skills.has(Magic.SKILL):
			sheet.begin_fold("Seek the hollow way (%d)" % tries.size(), "experiment")
			for sp in tries:
				var why := Magic.experiment_refusal(world, defs, pc, sp)
				var spell_id: String = sp
				sheet.compact({"icon": Pictures.of(defs, "spell:" + spell_id), "words": "Work out %s" % String(defs.get_def("spells", sp).label).to_lower(),
						"time": _duration(Magic.EXPERIMENT_HOURS * 60), "chips": [{"text": "%d%%" % Magic.experiment_percent(defs, pc), "tone": ""}],
						"enabled": why == "", "sub": ("%s %s" % [Magic.experiment_words(defs, pc, sp), why]).strip_edges(),
						"act": func():
							if _command({"type": "experiment", "spell": spell_id}):
								sheet.close()
								_begin()
							else:
								_open_magic()})
			sheet.end_fold()
	if not _cant.is_empty():
		sheet.begin_fold("Can't cast right now (%d)" % _cant.size(), "cast:no", false, true)
		for spec in _cant:
			sheet.compact(spec)
		sheet.end_fold()
	_cant = []


## 0.91.1 (playtest: "I have a scroll of flame edge but can't figure out how to read it. ok found it in
## craft, counterintuitive, put it in cast"): whether Do has a Cast tab (a spell known, or magic).
func _has_cast_tab(pc) -> bool:
	return not pc.spells.is_empty() or pc.skills.has(Magic.SKILL) or pc.skills.has(Oaksong.SKILL)   # (0.95: Oaksinging's songs are there)


## 0.95: a work of Oaksinging (its skill): listed under Cast, not Here or Craft.
func _is_song(pid: String) -> bool:
	return String(defs.get_def("processes", pid).get("skill", "")) == Oaksong.SKILL


## 0.95: Oaksinging's songs under Cast, for one who knows it: the stump song and each sung work, a
## row each (its rest a red chip), what can't be sung now in the red fold at the foot.
func _song_rows(pc) -> void:
	if not pc.skills.has(Oaksong.SKILL):
		return
	var opts := Work.options(world, defs, pc).filter(func(o): return _is_song(String(o[0])))
	if opts.is_empty():
		return
	sheet.heading("Oaksinging")
	var ready := opts.filter(func(o): return o[1] == "")
	_work_rows(ready + opts.filter(func(o): return o[1] != ""))
	_thorn_walk_row(pc)


## 1.1 (thornwall): "Sing a thornwall as I walk", a toggle, as a path laid as you walk is: every
## standing tree stepped onto is sung into a thornwall, each step waiting on the song.
func _thorn_walk_row(pc) -> void:
	if not defs.has("processes", Oaksong.WALL):
		return
	var on: bool = String(pc.ai.get(Oaksong.WALKING, "")) == Oaksong.WALL_TYPE
	var why: String = "" if on else Oaksong.walk_refusal(world, defs, pc)
	var words := "Singing a thornwall as I walk: on" if on else "Sing a thornwall as I walk"
	_spell_row({"icon": Pictures.of(defs, "structure:" + Oaksong.WALL_TYPE), "words": words, "title": words, "enabled": on or why == "",
			"time": _duration(int(defs.get_def("processes", Oaksong.WALL).labour_minutes)),
			"sub": "Every standing tree you step onto becomes thornwall." if on else (why if why != "" else "Every standing tree you step onto becomes thornwall, each step waiting on the song."),
			"act": func():
				if _command({"type": "sing_walk", "wall": "" if on else Oaksong.WALL_TYPE}):
					hud.toast("Every standing tree you step onto becomes thornwall." if not on else "No more thornwall sung as you walk.", Palette.TEXT, 4.0)
				_open_magic()})


## 0.91.1: each spell's scroll you carry (or a store of yours beside you holds) and don't know, under
## Cast: [scroll] "Read: flame edge", what it does as a chip, its price to learn in the card. One you can't learn yet waits in
## the "Can't cast right now" fold with why. Without magic there is no Cast tab, and Craft keeps them.
func _spell_scroll_rows(pc) -> void:
	var keys: Array = Calligraphy.readable(world, defs, pc).filter(func(k): return Calligraphy.kind_of(String(k)) == Calligraphy.SPELL)
	if keys.is_empty():
		return
	sheet.heading("Scrolls")
	for key in keys:
		var k: String = key
		var sp := Calligraphy.id_of(k)
		var rw: String = Calligraphy.read_refusal(defs, pc, k)
		_spell_row({"icon": _plan_icon(k), "words": "Read: %s" % Calligraphy.thing_words(defs, k), "title": Calligraphy.label(defs, k),
				"chips": ItemChips.spell_effect(defs, sp), "enabled": rw == "",   # (what it does; its lasting price to learn is in the words)
				"sub": rw if rw != "" else "Then the spell is yours, at its price: %s. Reading it uses it up." % Magic.learn_words(defs, sp),
				"act": func():
					_command({"type": "read", "item": Calligraphy.item_for(k), "plan": k})
					_open_magic()})


## A Cast row: drawn now when it can be done, else kept for the "Can't cast right now" fold.
func _spell_row(spec: Dictionary) -> void:
	if bool(spec.get("enabled", true)):
		sheet.compact(spec)
	else:
		_cant.append(spec)


## The Cast tab's top: what is working on you (a picture and the time left), the land here, the aura
## you hold (its price an hour, and Drop beside it), and each utility spell known (0.58: Tend the land
## for anyone who knows magic), with a mend's row for each person beside you who needs one (0.63).
func _cast_rows(pc) -> void:
	sheet.heading("Cast")
	var on := _active_chips(pc)
	if not on.is_empty():
		sheet.chip_line(on)
	for line in _active_rest(pc):
		sheet.note(line, Palette.TEXT)
	_land_note(Strain.place_of(world, defs, pc))   # 0.50: what casting here costs the land, and you
	var held := Magic.aura_of(pc)
	if held != "":   # 0.64: the aura held, and letting it go
		var hd: Dictionary = defs.get_def("spells", held)
		var drop := func():
			_command({"type": "drop_aura"})
			_open_magic()
		sheet.compact({"icon": Pictures.of(defs, "spell:" + held), "words": "Holding %s" % String(hd.label),
				"chips": ItemChips.aura_hourly(defs, held, pc) + ItemChips.spell_effect(defs, held),
				"sub": "Holding %s: %s an hour, and the land strained every hour it is held. %s" % [String(hd.label), Magic._hourly_words(defs, held, pc), Magic.effect_words(defs, held)],
				"side": {"text": "Drop", "act": drop, "title": "Drop %s" % String(hd.label), "body": "Let the aura go: its price stops, and so does what it does."}})
	for sp in Magic.known_utility(defs, pc):
		var sd: Dictionary = defs.get_def("spells", sp)
		var why := Magic.can_cast(world, defs, pc, sp, pc)
		var spell_id: String = sp
		var others := _heal_targets(pc, sp)   # 0.63: a mend for someone beside you who needs it
		for o in others:
			_heal_row(pc, sp, o, _open_magic)
		if why == "" or others.is_empty():   # (nothing to mend on yourself: the rows for those beside you say it all)
			var fx := String(sd.get("effect", {}).get("type", ""))
			_spell_row({"icon": Pictures.of(defs, "spell:" + spell_id), "words": String(sd.label),
					"time": _duration(Magic.channel_seconds(defs, sp) / 60) if Magic.channel_seconds(defs, sp) > 0 else "",
					"chips": ItemChips.spell_costs(defs, sp, pc) + ItemChips.spell_effect(defs, sp) + (ItemChips.aura_hourly(defs, sp, pc) if fx == "aura" else []) + _grown_chips(pc, sp),
					"enabled": why == "", "sub": (("%s %s" % [why, Magic.effect_words(defs, sp)]).strip_edges() if why != "" else Magic.effect_words(defs, sp)) + _grown_words(pc, sp),
					"act": func(): _cast_shown({"type": "cast", "spell": spell_id})})


## 0.99.1 (the designer, NPE notes: "the sheet stays open as the spell is cast. The sheet should close
## so I can see the spell being cast. Give every spell a small duration, even 1-2s real time"): a cast
## from the Cast sheet closes it, the caster gathers the spell's light for `cast_show_seconds` (real
## time, the world held), and then it is cast, where it can be seen. A spell worked a while (channelled)
## runs as work does. View only: the cast itself is the same command. The checks (a script runs the
## tree) cast at once unless they set the wind-up themselves.
var cast_show_seconds: float = -1.0   # < 0: CAST_SHOW_SECONDS in the game, none under a check
const CAST_SHOW_SECONDS := 1.5
var casting := {}   # the cast being shown, until it lands

func _cast_shown(cmd: Dictionary) -> void:
	var pc := world.pc_entity()
	sheet.close()
	var wait: float = cast_show_seconds if cast_show_seconds >= 0.0 else (0.0 if get_tree().get_script() != null else CAST_SHOW_SECONDS)
	if wait <= 0.0 or Magic.channel_seconds(defs, String(cmd.spell)) > 0:
		_cast_now(cmd)
		return
	_stop_time()
	casting = cmd
	var sd: Dictionary = defs.get_def("spells", String(cmd.spell))
	map_view.cast_windup(pc.id, String(cmd.spell))
	map_view.float_text(pc.id, String(sd.get("label", "")), Color(String(sd.get("glow", sd.get("colour", "#9fd6ff")))))
	var w = world
	get_tree().create_timer(wait).timeout.connect(func():
		if world != w or casting != cmd:
			return
		_cast_now(cmd))


func _cast_now(cmd: Dictionary) -> void:
	casting = {}
	_command(cmd)
	if Magic.channeling(world.pc_entity()):   # 0.58: a spell worked a while: let it run, as work does
		_begin()


## 0.82 (the designer: modifiers "shown on the spell once had"; cooldowns): a chip a modifier grown in
## the spell, and in a fight how many rounds until it can be cast again. The XP is never shown.
func _grown_chips(e, spell: String) -> Array:
	var out := []
	for m in Magic.mods_of(defs, e, spell):
		out.append({"text": String(m.label), "tone": "good"})
	var cd := Magic.cooling(e, spell)
	if cd > 0:   # 0.82 (the designer: cooldowns as icon and number): an hourglass and the rounds left
		out.append({"id": "time", "text": str(cd), "tone": "", "title": "Cooling", "body": "Ready again in %d round%s." % [cd, "" if cd == 1 else "s"]})
	return out


## The same in words for a row's card: " Grown: Smoulder: ...; Kindling: ...  Ready again in 3 rounds."
func _grown_words(e, spell: String) -> String:
	var out := ""
	var mw := Magic.mod_words(defs, e, spell)
	if mw != "":
		out += " Grown with use: %s." % mw
	var cd := Magic.cooling(e, spell)
	if cd > 0:
		out += " Ready again in %d round%s." % [cd, "" if cd == 1 else "s"]
	elif Magic.cooldown(defs, spell) > 0:
		out += " In a fight, %d round%s before it can be cast again." % [Magic.cooldown(defs, spell), "" if Magic.cooldown(defs, spell) == 1 else "s"]
	return out


## 0.65: the spells working on you, as pictures and the time left: a hearthglow, Keep on your pack,
## a ward (the aura held has its own row). The rest of Magic.active_words (bearing a knitted hurt, a
## working under way) stay words: `_active_rest`.
func _active_chips(pc) -> Array:
	var out := []
	if Magic.glowing(world, pc):
		out.append({"icon": Pictures.of(defs, "spell:" + String(pc.glow.spell)), "text": _duration(maxi(1, (int(pc.glow.until) - world.time) / 60)) + " left", "tone": "good"})
	if Magic.keeping(world, pc):
		out.append({"icon": Pictures.of(defs, "spell:keep"), "text": _duration(maxi(1, (int(pc.keep_until) - world.time) / 60)) + " left", "tone": "good"})
	if Magic.warded(world, pc):
		out.append({"icon": Pictures.of(defs, "spell:ward"), "text": "%ds left" % maxi(0, int(pc.ai.ward.until) - world.time), "tone": "good"})
	if Magic.burning(world, pc):   # 0.90: witchfyre
		out.append({"icon": Pictures.of(defs, "spell:" + String(pc.ai.fyre.s)), "text": _duration(maxi(1, (int(pc.ai.fyre.until) - world.time) / 60)) + " left", "tone": "good"})
	return out


## 0.69.1 (playtest: "people sparkle from enchantments... tapping a person must show what
## enchantments/spells are on them and their gear"): every working that makes someone glow on the
## map (view/map_fx.gd `_draw_spells`), as things for an icon row: the spell's picture framed in its
## glow, the time left in the corner, a tap for what it is. On them: a hearthglow, Keep on their
## pack, a ward, an aura held, a glimmer's light, the risen's cold; on their gear: each enchanted
## thing carried, by its enchantment. [] when nothing is.
func _magic_things(e) -> Array:
	var out := []
	if e == null or e.kind != "person":
		return out
	var add := func(spell: String, badge: String, title: String, body: String):
		var sd: Dictionary = defs.get_def("spells", spell)
		out.append({"tex": Pictures.spell(defs, spell), "badge": badge, "title": title, "body": body, "abbr": String(sd.get("label", spell)).left(5),
				"tone": Color(String(sd.glow)) if sd.has("glow") else Palette.BORDER, "spell": spell})
	if Magic.glowing(world, e):
		var gs := String(e.glow.get("spell", ""))
		add.call(gs, _left_badge(int(e.glow.until)), "%s · on %s" % [EventText.spell_label(defs, gs), _them(e)], "%s for %s more." % [EventText.spell_label(defs, gs), _duration(maxi(1, (int(e.glow.until) - world.time) / 60))])
	if Magic.keeping(world, e):
		add.call("keep", _left_badge(int(e.keep_until)), "Keep · on %s pack" % ("your" if e.id == world.pc else e.name + "'s"), "Nothing carried spoils for %s." % _duration(maxi(1, (int(e.keep_until) - world.time) / 60)))
	if Magic.burning(world, e):   # 0.90: witchfyre
		var fs := String(e.ai.fyre.get("s", ""))
		add.call(fs, _left_badge(int(e.ai.fyre.until)), "%s · in %s" % [EventText.spell_label(defs, fs), _them(e)],
				"A fire in the body for %s more: food cooked with no fire, %d warmth a cooking; a blow in hand burns its striker for %d." % [_duration(maxi(1, (int(e.ai.fyre.until) - world.time) / 60)), int(e.ai.fyre.get("k", 0)), int(e.ai.fyre.get("b", 0))])
	if Magic.warded(world, e):
		var ws := String(e.ai.ward.get("spell", "ward"))
		add.call(ws, "%ds" % maxi(0, int(e.ai.ward.until) - world.time), "%s · on %s" % [EventText.spell_label(defs, ws), _them(e)], "Blows do %d less, for %d s more." % [Magic.ward_armour(world, defs, e), maxi(0, int(e.ai.ward.until) - world.time)])
	var held := Magic.aura_of(e)
	if held != "":
		add.call(held, "held", "%s · held by %s" % [EventText.spell_label(defs, held), _them(e)], PlainNotes.of(String(defs.get_def("spells", held).get("notes", ""))))
	var lt: Dictionary = e.ai.get("light", {})
	if String(lt.get("spell", "")) != "" and world.time < int(lt.get("until", 0)):
		add.call(String(lt.spell), _left_badge(int(lt.until)), "%s · about %s" % [EventText.spell_label(defs, String(lt.spell)), _them(e)], "A cold light for %s more." % _duration(maxi(1, (int(lt.until) - world.time) / 60)))
	if e.ai.has("undead") and defs.has("spells", "raise_thrall"):
		add.call("raise_thrall", "", "Risen", "Raised from the dead by the hollow arts: it serves whoever raised it.")
	for st in e.inventory:
		var en = st.get("en")
		if not (en is Dictionary) or int(en.get("until", 0)) <= world.time:
			continue
		var sp := String(en.get("id", ""))
		var n := Enchant.days_left(world, en)
		add.call(sp, "%dd" % n, "%s · %s" % [_cap(Quality.words(defs, String(st.item), int(st.get("q", 0)))), Enchant.mark(defs, sp)], Enchant.card_words(world, defs, en))
	return out


## "3h", "2d", "40m": the time left to `until`, for a corner.
func _left_badge(until: int) -> String:
	var mins: int = maxi(1, (until - world.time) / 60)
	if mins >= 48 * 60:
		return "%dd" % (mins / (24 * 60))
	return ("%dh" % (mins / 60)) if mins >= 60 else ("%dm" % mins)


func _them(e) -> String:
	return "you" if e.id == world.pc else String(e.name)


## The icon row of `_magic_things` under its word ("Magic"), when there is any.
func _magic_row(e) -> void:
	var things := _magic_things(e)
	if not things.is_empty():
		sheet.icons(things, "Magic", Palette.HEARTH)


func _active_rest(pc) -> PackedStringArray:
	var out := PackedStringArray()
	for line in Magic.active_words(world, defs, pc):
		if line.begins_with("Kept:") or line.begins_with("Warded:") or line.begins_with("Holding "):
			continue
		if Magic.burning(world, pc) and line.begins_with(String(defs.get_def("spells", String(pc.ai.fyre.s)).get("label", "Witchfyre")) + ":"):
			continue   # 0.90: its chip says it
		if Magic.glowing(world, pc) and line.begins_with(String(defs.get_def("spells", String(pc.glow.spell)).get("label", "Warmth")) + ":"):
			continue
		out.append(line)
	return out


## 0.42 (M): every bolt known, each paid in its own needs: tap one to make it the one your Magic
## stance throws while you can pay for it (else the hardest you can). 0.65: compact rows, "first"
## on the one thrown first; a single bolt is one row, its card saying how it is thrown.
func _bolt_rows(pc) -> void:
	var bolt := Magic.bolt_weapon(defs, pc)
	if bolt.is_empty():
		return
	var all_bolts := Magic.bolts(defs, pc)
	sheet.heading("Bolts · thrown in a fight")
	var chosen := String(pc.ai.get("bolt", ""))
	for b in all_bolts:
		var bid := String(b.id)
		var first: bool = bid == chosen or (chosen == "" and bid == String(bolt.spell))
		var payable := Magic.survivable(defs, pc, bid)
		var chips: Array = ItemChips.spell_costs(defs, bid, pc) + ItemChips.spell_effect(defs, bid) + _grown_chips(pc, bid)
		if first and all_bolts.size() > 1:
			chips.append({"text": "first", "tone": "good"})
		sheet.compact({"icon": Pictures.of(defs, "spell:" + bid), "words": String(b.label), "chips": chips,
				"sub": "%s%s Thrown in a fight%s%s" % [Magic.effect_words(defs, bid), "" if payable else " Too spent to throw it now.",
						": each draws on its own needs, and when one runs low the next you can pay for is thrown. Tap one to throw it first." if all_bolts.size() > 1 else ", then attack.",
						_grown_words(pc, bid)],
				"act": func():
					if all_bolts.size() > 1 and bid != chosen:
						_command({"type": "choose_bolt", "spell": bid})
						_open_magic()})


## Dark magic (slice 6): each spell again, paid by someone within reach.
func _dark_rows(pc) -> void:
	if Dark.art_of(defs, pc) == "":
		return
	var payers := Dark.payers(world, defs, pc)
	sheet.more("The hollow art%s" % ("" if not payers.is_empty() else ": nobody near enough"), "The hollow art", "You know the hollow art: a spell's price can be paid by someone within %d tiles.%s" % [Dark.reach(defs, pc),
			"" if not payers.is_empty() else " Nobody is near enough."])
	for sp in Magic.known_utility(defs, pc):
		var sd: Dictionary = defs.get_def("spells", sp)
		if not sd.has("cast_cost") or not sd.cast_cost.has("need"):   # 0.83.3: knit's price is the caster's own hurt (hp): nobody else pays it (it crashed can_cast)
			continue
		for who in payers:
			var why := Magic.can_cast(world, defs, pc, sp, pc, who)
			var spell_id: String = sp
			var who_id: int = who.id
			_spell_row({"icon": Pictures.of(defs, "spell:" + spell_id), "words": "%s from %s" % [sd.label, who.name],
					"chips": ItemChips.spell_costs(defs, sp) + ItemChips.spell_effect(defs, sp), "enabled": why == "",
					"sub": ("%s %s %s's %s pays: they feel it and don't know why; anyone awake within %d tiles sees it." % [why, Magic.effect_words(defs, sp), who.name,
							String(defs.get_def("needs", String(sd.cast_cost.get("need", "food"))).get("label", "need")).to_lower(), Dark.WITNESS_WITHIN]).strip_edges(),
					"act": func(): _cast_shown({"type": "cast", "spell": spell_id, "from": who_id})})


## 0.63 (playtest: Do → Magic said "Yara has nothing to mend" with Orrin, broken-armed, beside her;
## mending him was only on his Talk sheet): those within a healing spell's reach (mend, knit) who
## are hurt or poorly, nearest first, as the Talk sheet's row offers it.
const HEAL_EFFECTS := ["mend", "knit"]

func _heal_targets(pc, sp: String) -> Array:
	var sd: Dictionary = defs.get_def("spells", sp)
	var out := []
	if int(sd.get("range", 0)) <= 0 or not String(sd.get("effect", {}).get("type", "")) in HEAL_EFFECTS or pc.pos == null:
		return out
	for o in world.living_people():
		if o.id == pc.id or o.kind != "person" or o.tier != 1 or o.pos == null or o.hostile or o.ai.has("undead"):
			continue
		if Combat.dist(o.pos, pc.pos) > int(sd.range) or not _hurt(o):
			continue
		var wants: bool = (int(o.hp) < int(o.hp_max) or not Injuries.treatable(world, defs, o).is_empty()) if String(sd.effect.type) == "mend" \
				else not Injuries.set_in(world, defs, o).is_empty()   # (only what the spell would do something for: not a cough)
		if wants:
			out.append(o)
	out.sort_custom(func(a, b):
		var da: int = Combat.dist(a.pos, pc.pos)
		var db: int = Combat.dist(b.pos, pc.pos)
		return da < db if da != db else a.id < b.id)
	return out


## A healing spell's row for someone beside you: "Mend Orrin" [rest]−30 [hp]+4, with why not.
func _heal_row(pc, sp: String, o, back: Callable) -> void:
	var sd: Dictionary = defs.get_def("spells", sp)
	var why := Magic.can_cast(world, defs, pc, sp, o)
	var spell_id: String = sp
	var who_id: int = o.id
	_spell_row({"icon": Pictures.of(defs, "spell:" + spell_id), "words": "%s %s" % [sd.label, o.name],
			"chips": ItemChips.spell_costs(defs, sp, pc) + ItemChips.spell_effect(defs, sp), "enabled": why == "",
			"sub": ("%s %s is beside you. %s" % [why, o.name, Magic.effect_words(defs, sp)]).strip_edges(),
			"act": func(): _cast_shown({"type": "cast", "spell": spell_id, "target": who_id})})


## Craft: what can be made here from the pack (a station's work where one is beside you).
func _open_craft() -> void:
	if _sleeping or not world.pc_entity().alive:
		return
	_stop_time()
	var pc := world.pc_entity()
	sheet.open("What to make")
	_do_tabs("craft")
	if pc.action != null and pc.action.type in ["work", "build"]:
		sheet.action("Stop what you're doing", "", true, func():
			_command({"type": "stop"})
			sheet.close())
	var opts := Work.options(world, defs, pc).filter(func(o): return _is_craft(o[0]) and not _is_song(o[0]) and _knows_lore(pc, o[0]))   # (0.95: songs are Cast's)
	# What can be started now first; the rest (with why not) after.
	var ready := opts.filter(func(o): return o[1] == "")
	var not_yet := opts.filter(func(o): return o[1] != "" and Knowledge.can_make(defs, pc, String(o[0])))
	# 0.68 (knowledge, systems/knowledge.gd): a recipe not known folds on its own at the end, as
	# Build's "Don't know how yet", each row saying how it is learned
	var unknown := opts.filter(func(o): return o[1] != "" and not Knowledge.can_make(defs, pc, String(o[0])))
	# 0.85 (the designer: "put secondary-resource crafts (smelt iron, make charcoal, and other refining
	# steps whose output is an input to other crafts) at the top, ordered by complexity/time"): those
	# first, under one heading, by how many steps lie under them, then time (`refining_rank`)
	var refine := func(o): return not refining_rank(String(o[0])).is_empty()
	var by_rank := func(a, b):
		var ra: Array = refining_rank(String(a[0]))
		var rb: Array = refining_rank(String(b[0]))
		return int(ra[0]) < int(rb[0]) or (int(ra[0]) == int(rb[0]) and (int(ra[1]) < int(rb[1]) or (int(ra[1]) == int(rb[1]) and String(ra[2]) < String(rb[2]))))
	var r_ready := ready.filter(refine)
	var r_not := not_yet.filter(refine)
	r_ready.sort_custom(by_rank)
	r_not.sort_custom(by_rank)
	if not r_ready.is_empty() or not r_not.is_empty():
		sheet.heading("Materials")
		_work_rows(r_ready)
		if not r_not.is_empty():
			sheet.begin_fold("Materials: Can't make yet (%d)" % r_not.size(), "not_yet:materials", false, true)
			_work_rows(r_not)
			sheet.end_fold()
	ready = ready.filter(func(o): return not refine.call(o))
	not_yet = not_yet.filter(func(o): return not refine.call(o))
	_by_skill(ready, not_yet, "Can't make yet", "not_yet")
	if not unknown.is_empty():
		sheet.begin_fold("Don't know how yet (%d)" % unknown.size(), "craft:unknown", false, true)
		_work_rows(unknown)
		sheet.end_fold()
	var apart := _crafted_structure_rows()   # 0.99.1: a chest, made like a craft and set down like a building
	apart += _take_apart_rows(_open_craft)   # 0.46
	apart += _read_plan_rows(pc, _open_craft)   # 0.83.3: a written building plan carried, to read
	apart += _ink_plan_rows(pc, _open_craft)   # 0.83.3: plans in ink to read or write (were Here's)
	if opts.is_empty() and apart == 0:
		sheet.note("Nothing to make here. Some things want a fire, a drying rack, or a forge beside you.")
	sheet.fit()


## 0.99.1 (the designer, NPE notes: statuses like Drenched on the row between the weather and the
## needs, coloured good green, bad orange, really bad red, neutral blue): how the player is, as
## [[words, how]] for `hud.show_statuses`. Wet (Damp bad, Drenched grave); each sickness (grave in
## a stage that can kill, bad untreated, neutral once treated); each injury still to heal (bad
## untreated, neutral once seen to; a lasting one that has set isn't news); a ward (good); a light
## carried lit (neutral). A tap opens Health.
func statuses(pc) -> Array:
	var out := []
	if pc.ai.has(Needs.Drench.KEY):
		var dw: String = Needs.Drench.word(pc)
		out.append([dw, "grave" if Needs.Drench.level(pc) >= Needs.Drench.DRENCHED_AT else "bad"])
	for c in pc.conditions:
		var d: Dictionary = defs.get_def("diseases", String(c.id))
		var st: Dictionary = Disease.stage_def(defs, c)
		var how := "neutral" if c.get("treated", false) else ("grave" if float(st.get("effects", {}).get("kills_after_days", 0.0)) > 0.0 else "bad")
		out.append(["%s (%s)" % [String(d.label), String(st.get("label", "")).to_lower()], how])
	for inj in pc.injuries:
		var idef: Dictionary = defs.get_def("injuries", String(inj.get("id", "")))
		var treated: bool = inj.get("treated", false)
		if treated and float(idef.get("heals_after_days", 0.0)) <= 0.0:
			continue   # (a lost eye, set: it's who you are now, not how you are)
		out.append([String(idef.get("label", "Hurt")), "neutral" if treated else "bad"])
	if Magic.warded(world, pc):
		out.append(["Warded", "good"])
	if not Light.lit(world, pc).is_empty():
		out.append(["Lit", "neutral"])
	return out


## 0.99.1 (the designer, NPE notes: "chest should be in craft, not build, even if technically the
## game treats it as a building"): furniture the sim keeps as a structure (a chest) is listed under
## Craft, a row like Build's (set down where you tap), and left out of Build.
func _crafted_structure(d: Dictionary) -> bool:
	return bool(d.get("chest", false))


func _crafted_structure_rows() -> int:
	var Plans = load("res://sim/systems/plans.gd")
	var pc := world.pc_entity()
	var ids := []
	for id in defs.listed("structures"):
		var d: Dictionary = defs.get_def("structures", id)
		if d.has("build") and _crafted_structure(d) and not (Plans.needs_plan(defs, id) and not Plans.knows(pc, id)):
			ids.append(String(id))
	if ids.is_empty():
		return 0
	sheet.heading("To set down")
	for id in ids:
		var why: String = Plans.place_refusal(defs, pc, id)
		_build_row(id, why == "", why)
	return ids.size()


## 0.85: a craft that refines a material for other crafts (smelt iron, make charcoal, spin yarn,
## tan leather: an output that another craft takes in, and that is not food, clothing, a tool or a
## weapon) ranks [steps, minutes]: steps = 1 + the most steps among the crafts making its inputs
## (charcoal 1, iron 2: it takes charcoal), then its labour. [] for any other craft. Fixed by the
## data, so worked out once per definitions.
var _refine_defs = null
var _refine := {}

func refining_rank(pid: String) -> Array:
	if not is_same(_refine_defs, defs):
		_refine_defs = defs
		_refine = {}
		var crafts := defs.listed("processes").filter(func(id): return _is_craft(String(id)))
		var taken := {}   # item -> taken in by some craft
		var made_by := {}   # item -> [craft, ...]
		for id in crafts:
			var d: Dictionary = defs.get_def("processes", id)
			for i in d.get("inputs", []):
				taken[String(i.item)] = true
			for o in d.get("outputs", []):
				if not made_by.has(String(o.item)):
					made_by[String(o.item)] = []
				made_by[String(o.item)].append(String(id))
		var steps := {}
		var depth := func(f: Callable, id: String, seen: Dictionary) -> int:
			if steps.has(id):
				return int(steps[id])
			if seen.has(id):
				return 1
			seen[id] = true
			var most := 0
			for i in defs.get_def("processes", id).get("inputs", []):
				for m in made_by.get(String(i.item), []):
					if m != id:
						most = maxi(most, f.call(f, String(m), seen))
			seen.erase(id)
			steps[id] = most + 1
			return most + 1
		for id in crafts:
			var d: Dictionary = defs.get_def("processes", id)
			var outs: Array = d.get("outputs", [])
			if outs.is_empty() or not outs.all(func(o): return taken.has(String(o.item)) and _is_material(String(o.item))):
				continue
			_refine[String(id)] = [depth.call(depth, String(id), {}), int(d.get("labour_minutes", 0)), String(d.label)]
	return _refine.get(pid, [])


## Whether an item is a material (made to be made into something), not something used as it is.
func _is_material(item: String) -> bool:
	var d: Dictionary = defs.get_def("items", item)
	var tags: Array = d.get("tags", [])
	if "clothing" in tags or "tool" in tags or d.has("weapon") or d.has("block") or d.has("slot"):
		return false
	return float(d.get("properties", {}).get("nutrition", 0.0)) <= 0.0 and float(d.get("properties", {}).get("hydration", 0.0)) <= 0.0


## 0.35: a building plan carried (an item that `teaches_plan`), to read (0.83.3: on Craft, with the
## plans in ink). Returns how many.
func _read_plan_rows(pc, back: Callable) -> int:
	var to_read: Array = Lazy.l("res://sim/systems/plans.gd").readable(world, defs, pc)
	if to_read.is_empty():
		return 0
	sheet.heading("Building plans")
	for item in to_read:
		var idd: Dictionary = defs.get_def("items", item)
		var it: String = item
		sheet.next_icon = UI.icon(defs, item)   # 0.43: a picture in the button
		sheet.action("Read the %s" % String(idd.label).to_lower(), "Then you know how a %s is built. The writing stays with you." % String(defs.get_def("structures", String(idd.teaches_plan)).label).to_lower(), true, func():
			_command({"type": "read", "item": it})
			back.call())
	return to_read.size()


## 0.46: a process that wants a lore (the poisoner's craft) is shown only to someone who knows it.
func _knows_lore(pc, pid: String) -> bool:
	var lore := String(defs.get_def("processes", pid).get("requires", {}).get("lore", ""))
	return lore == "" or lore in pc.ai.get("lore", [])


## 0.46 (playtest: "deconstruct a crafted item, get some of its original components back"): what
## you carry (or the home store beside you holds) that comes apart, each with what comes back
## at your skill; what can't yet (untaught, no forge beside) folded with why. Returns how many
## can be taken apart now.
func _take_apart_rows(back: Callable) -> int:
	var pc := world.pc_entity()
	var items := []
	var shelf = Work.home_store_beside(world, defs, pc)
	for src in [pc.inventory] + ([shelf.storage] if shelf != null else []):
		for st in src:
			if Unmake.can_be(defs, String(st.item)) and not String(st.item) in items:
				items.append(String(st.item))
	if items.is_empty():
		return 0
	var ready := []
	var not_yet := []
	for it in items:
		(ready if Unmake.refusal(world, defs, pc, it) == "" else not_yet).append(it)
	# 0.55 (playtest: "Collapse the 'Take apart' menu items in Do (and probably Here) - they take up too
	# much real estate"): under one row that opens them (remembered open, as every fold is).
	if not ready.is_empty():
		sheet.begin_fold("Take apart (%d)" % ready.size(), "apart:yes")
		for it in ready:
			_take_apart_row(pc, it, back)
		sheet.end_fold()
	if not not_yet.is_empty():
		sheet.begin_fold("Can't take apart here (%d)" % not_yet.size(), "apart:no", false, true)
		for it in not_yet:
			_take_apart_row(pc, it, back)
		sheet.end_fold()
	return ready.size()


func _take_apart_row(pc, item: String, back: Callable) -> void:
	var why: String = Unmake.refusal(world, defs, pc, item)
	var label: String = String(defs.get_def("items", item).label)
	var item_id := item
	sheet.next_icon = UI.icon(defs, item)
	sheet.sure_action("Take apart %s · %s" % [EventText._a_thing(defs, item), _duration(Unmake.seconds(defs, pc, item) / 60)],   # 0.69.1: a second tap
			why if why != "" else _take_apart_words(pc, item), why == "", func():
				if _command({"type": "take_apart", "item": item_id}):
					sheet.close()
					_begin()
				else:
					back.call())


## "About 1 pole in 4 comes back (crafting 2: 30%); the rest is lost." for the screen.
func _take_apart_words(pc, item: String) -> String:
	var skill := Unmake.skill_of(defs, item)
	var lvl := float(pc.skills.get(skill, 0.0))
	var bits := PackedStringArray()
	for r in Unmake.returns(defs, pc, item, Inventory.best_grade(pc.inventory, item) if Inventory.count(pc.inventory, item) > 0 else 0):
		bits.append("%s %s" % [_num(snappedf(float(r[1]), 0.01)), String(defs.get_def("items", String(r[0])).label).to_lower()])
	return "On average %s back, the rest lost (%s %d: %d%% of what made it, more with skill, to %d%%)." % [
			Work.list_words(Array(bits)), String(defs.get_def("skills", skill).get("label", skill)).to_lower(), int(lvl),
			roundi(Unmake.share(defs, pc, item) * 100.0), roundi(Unmake.CAP * 100.0)]


## 0.66.1: whether Here has anything to show: the promise line or a row (drawn and thrown away;
## about 25 ms on the dev PC, so kept while the player stands on the same tile, in the same game
## minute, with the same pack and the same thing in hand).
var _here_key := []
var _here_was := false

func _here_any() -> bool:
	var pc := world.pc_entity()
	# 0.99 (campfire_here_stale; the designer: "When I build a campfire I'm already standing next to, I
	# don't get a "here" menu to work on it until I walk a tile and the game ticks over"): a plan laid
	# beside you changes none of the rest, so the plans and the structures are in the key too.
	var key := [world, pc.pos, world.time / 60, str(pc.inventory).hash(), str(pc.action).hash(), pc.ai.get("sally", {}).size(),
			world.plans.size(), world.structures.size(), world.structures_gen]
	if key == _here_key:
		return _here_was
	_here_key = key
	_here_was = ChoreList.promise_line(world, defs) != "" or sheet.probe(func(): _here_rows(_open_do)) > 0
	return _here_was


func _open_do() -> void:
	if _sleeping or not world.pc_entity().alive:
		return
	if not _here_any():   # 0.66.1: nothing here: Craft, and Do keeps Here as the tab to come back to
		_open_craft()
		_do_last = "here"
		return
	_stop_time()
	sheet.open("What to do here")
	_do_tabs("here")
	var promised := ChoreList.promise_line(world, defs)   # 0.45: a hand you promised someone (0.65: from Now, gone)
	if promised != "":
		sheet.note(promised, Palette.HEARTH)
	_here_rows(func(): _reopen_fresh(_open_do))   # 0.88: redrawn after a tap, afresh
	sheet.fit()


## 0.63 (playtest: "a plan just placed (the raft, beside you) is not on Do -> Now at all; its 'Work on
## it' is far down Here, under the gathering rows"): every plan beside you, the newest first, at the
## top of Now and Here: what you laid out is what you came to do. Returns how many.
func _plan_rows(back: Callable) -> int:
	var pc := world.pc_entity()
	var n := 0
	for pl in Building.plans_near(world, defs, pc):
		var pd: Dictionary = defs.get_def("structures", pl.type)
		var need := Building.missing(defs, pl)
		var left := _duration(int(Building.hours_left(defs, pl) * 60))
		var sub := ("Still needs %s." % Building.materials_words(defs, need)) if not need.is_empty() else "%s of work left." % left
		# 0.97 (the designer: green "because they are already loaded into the plan or green because they're
		# in my pack and I need to press build"): which it is, said (a tick on a chip: on the plan already)
		if need.is_empty():
			sub = "Everything is on it: %s of work left." % left
		elif need.keys().all(func(it): return Building.on_hand(world, defs, pc, pl, String(it)) >= int(need[it])):
			sub = "What it still needs is in your pack or beside it: working on it puts that on. Then %s of work." % left
		if int(pl.get(Building.TREES, 0)) > 0:   # 0.91.1: laid on trees (Building.ground_work)
			sub += " It stands on trees: %s of that is clearing them, and the wood is left beside it." % _duration(int(pl[Building.TREES]))
		n += 1
		var plan_id: int = pl.id
		var go := func():
			if _command({"type": "build", "plan": plan_id}):
				sheet.close()
				_begin()
			else:
				back.call()
		# 0.65 (phase 2): one compact row a plan, [picture] "Work on nest" "1hr", what it still needs
		# under it as Build's rows say it (red), and a small × at its end to cancel it.
		# 0.62.1 (playtest: "Plan rows don't say what's missing; only a toast after tapping"): on the row itself
		if Graves.is_move_plan(pl):   # 0.97: the burial ground's move (sim/systems/graves.gd)
			sub = "The graves are lifted, carried, and laid again here, the dead with them: %s of work left." % left
		var spec := {"icon": Pictures.of(defs, "structure:" + String(pl.type)), "words": "Move the burial ground" if Graves.is_move_plan(pl) else (("Work on %s" % String(pd.label).to_lower()) if not Wear.is_wear_plan(pl) else Wear.plan_words(defs, pl)),
				"time": left, "sub": sub, "act": go,
				# 0.66.1 (as Build's rows): what it still needs, a red chip a material, in the row
				"chips": _plan_chips(pc, pl)}
		if need.is_empty():   # 0.97: the green said in words, on the row itself
			spec["note"] = "All on it · just work"
			spec["note_colour"] = Palette.NOTE
		elif need.keys().all(func(it): return Building.on_hand(world, defs, pc, pl, String(it)) >= int(need[it])):
			spec["note"] = "In your pack · working puts it on"
			spec["note_colour"] = Palette.NOTE
		if Building.cancel_refusal(world, pc, pl) == "":   # 0.60: never another household's plan
			spec["side"] = {"text": "×", "title": "Cancel this plan", "body": "Cancel this plan: the materials already brought come back to you.", "act": func():
				_command({"type": "cancel_plan", "plan": plan_id})
				back.call()}
		sheet.compact(spec)
	return n


## 0.68 (playtest: Do → Work on it): a plan's materials as chips, [picture] how many: green where it is
## covered (all of it delivered already, the number being what went in; or what it still needs is
## carried or kept beside it, as Building.deliver would draw on, the number what it still needs),
## red where what's at hand falls short.
func _plan_chips(pc, pl: Dictionary) -> Array:
	var out := []
	var need := Building.missing(defs, pl)
	var mats: Dictionary = Building.inputs_of(defs, pl)
	var order: Array = mats.keys()
	for it in need:
		if not it in order:
			order.append(it)
	for it in order:
		var item := String(it)
		var left := int(need.get(item, 0))
		if left <= 0:
			out.append({"icon": UI.icon(defs, item), "text": "✓" + str(int(pl.get("delivered", {}).get(item, mats.get(item, 0)))), "tone": "good"})   # 0.97: on the plan already (a tick), not merely at hand
			continue
		var have := Building.on_hand(world, defs, pc, pl, item)
		out.append({"icon": UI.icon(defs, item), "text": str(left), "tone": "good" if have >= left else "bad"})
	return out


## The Here tab's rows. `back` reopens the tab after a row that keeps it open. Returns how many
## things can be done.
func _here_rows(back: Callable) -> int:
	var pc := world.pc_entity()
	var n := 0
	var band := Sally.refused_band(world, pc)
	if not band.is_empty() or not pc.ai.get("sally", {}).is_empty():   # 0.66: lead them out, or Go home
		_sally_rows(band, back)
		n += 1
	n += _plan_rows(back)
	var lit := Light.lit(world, pc)
	if lit.has("fyre"):
		lit = {}   # 0.90: a witchfyre's light isn't put out (its chip under Magic says it)
	var lightable := Light.lightable(defs, pc, world)   # (0.99.1: a torch in a pile beside you too)
	if not lit.is_empty() or not lightable.is_empty():
		sheet.heading("Light")
		n += lit.size() + lightable.size()
		if not lit.is_empty():   # 0.65: compact rows, the light's reach and hours as chips
			sheet.compact({"icon": _light_icon(lit), "words": "Douse the light", "sub": _cap(Light.words(world, defs, pc)) + ".",
					"chips": ([{"id": "light", "text": str(int(lit.get("radius", 0))), "tone": ""}] if int(lit.get("radius", 0)) > 0 else []) + [{"id": "time", "text": _duration(maxi(1, (int(lit.get("until", world.time)) - world.time) / 60)), "tone": ""}],
					"act": func():
						_command({"type": "douse"})
						back.call()})
		for item in lightable:
			var ld: Dictionary = defs.get_def("items", item)
			var spec: Dictionary = ld.light
			var sub := "%d tiles of light for %s%s." % [int(spec.radius), _duration(int(float(spec.hours) * 60)), (", burning 1 %s" % defs.get_def("items", spec.fuel).label.to_lower()) if spec.has("fuel") else ", and the torch is spent"]
			var chips: Array = ItemChips.of(defs, null, item)
			if spec.has("fuel"):
				chips.append({"icon": UI.icon(defs, String(spec.fuel)), "text": "−1"})
			sheet.compact({"icon": UI.icon(defs, item), "words": "Light %s" % String(ld.label).to_lower(), "sub": sub, "chips": chips,
					"act": func():
						if _command({"type": "light", "item": item}):
							back.call()})
	if pc.action != null and pc.action.type in ["work", "build", "unmake", "pitch"]:
		n += 1
		sheet.action("Stop what you're doing", "", true, func():
			_command({"type": "stop"})
			sheet.close())
	n += _travel_rows(back)   # 0.62: the tent you carry, a raft beside you
	n += _remedy_rows(back)   # 0.46: a remedy carried, for yourself
	n += _poison_rows(back)   # 0.46: the poisoner's craft, for those who know it
	# 0.16 (playtest): Do is what this spot offers (gathering, the field, the herd, the fire,
	# a plan); what's made from the pack is under Craft, so the list here stays short.
	var opts := Work.options(world, defs, pc).filter(func(o): return not _is_craft(o[0]) and not _is_song(o[0]) and _knows_lore(pc, o[0]))   # (0.95: songs are Cast's)
	var can := opts.filter(func(o): return o[1] == "")
	var cant := opts.filter(func(o): return o[1] != "")
	n += can.size()
	_by_skill(can, cant, "Can't do now", "cant")
	if true:   # 0.65: Here has it (the greyed row stays in its fold with why: 0.62.1)
		# 0.43 (playtest: "Was tending turnip field and it became ripe mid-tend. Now there's no
		# button to harvest it"): his day-100 export has the harvest refused for a full pack
		# (53 turnips carried from two other fields), and Now shows only what can be done, so
		# the ripe field vanished from it. What the spot offers but the pack can't take is a
		# row here that opens the pack to make room.
		var packed := opts.filter(func(o): return String(o[1]).contains("pack is too full"))
		if not packed.is_empty():
			sheet.heading("Make room first")
			for o in packed:
				var pd: Dictionary = defs.get_def("processes", o[0])
				sheet.next_icon = _process_icon(o[0])
				sheet.nav("%s · pack too full" % pd.label, "%s Open the pack to store or drop something, then come back to it." % String(o[1]), true, _open_pack)
				n += 1
	var f = Fire.fire_near(world, defs, pc.pos)
	if f != null and bool(defs.get_def("structures", f.type).burns.get("magic", false)):   # 0.77: a glow-lantern is charged by a cast
		sheet.heading(defs.get_def("structures", f.type).label)
		n += _glow_row(f, back)
		f = null
	if f != null:
		var fd: Dictionary = defs.get_def("structures", f.type)
		sheet.heading(fd.label)
		# 0.91.1 (playtest: "Every time I add firewood to the forge the sheet flickers up and down so I
		# can't repeatedly tap the button"): a log on the fire redraws Do in place (the same sheet,
		# 0.53's anchor: the scroll kept, the button under the thumb), not closed and opened afresh
		# as the 0.88 rows after a tap are (`_reopen_fresh`: a frame hidden, then a frame at the top)
		n += _fuel_rows(pc, f, _open_do)
	for c in Chest.beside(world, defs, pc.pos):   # 0.99: a chest beside you opens on the Pack sheet's chest tab
		n += 1
		sheet.heading("Chest")
		sheet.next_icon = Pictures.of(defs, "structure:" + String(c.type))
		var cmine: bool = Chest.may_open(world, defs, c, pc)
		sheet.nav(_cap(Chest.whose_words(world, defs, c, pc)) + (" · %d kinds" % c.storage.size() if cmine else " · locked"),
				"Open it." if cmine else "Only its owner can open it.", true, func():
					_pack_tab = "chest"
					_open_pack())
		break
	if Inventory.count(pc.inventory, Chest.ITEM) > 0:   # 0.99: a carried chest set down indoors
		n += 1
		sheet.heading("Chest")
		var sw := Chest.set_refusal(world, defs, pc)
		sheet.action("Set the chest down", sw if sw != "" else "Here, indoors: it stands again, and it's yours.", sw == "", func():
			if _command({"type": "set_chest"}):
				hud.toast("The chest stands here now.", Palette.GOOD)
			_open_do())
	for nest in _nests_beside(pc):   # 0.38 playtest: eggs set to hatch
		var nid: int = nest.id
		var held: int = Livestock.nest_eggs(defs, nest)
		n += 1
		sheet.heading("Nest")
		sheet.next_icon = Pictures.of(defs, "structure:" + String(nest.type))   # 0.43: a picture in the button
		sheet.nav("The nest · %d egg%s%s" % [held, "" if held == 1 else "s", ", a hen sitting" if nest.has("hen") else ""],
				Livestock.nest_words(world, defs, nest), true, func(): _open_nest(nid))
	# 0.35: building plans (systems/plans.gd): work one out beside a building, or read one.
	var Plans = load("res://sim/systems/plans.gd")
	var to_study: Array = Plans.study_options_beside(world, defs, pc)   # 0.54.2: [structure, plan]: a ruin's plans too
	var to_read: Array = Plans.readable(world, defs, pc)
	n += to_study.size()
	if not to_study.is_empty():
		sheet.heading("Building plans")
		for o in to_study:
			_study_action(o[0], String(o[1]), back)
	n += _hemp_rows(pc, back)   # 0.68: hemp to ret (0.83.3: the plans in ink are Craft's)
	n += _burn_rows(pc, back)   # 0.57: writing into a lit fire beside you
	n += _tidy_rows(pc, back)   # 0.72: a pile beside you taken up for the place's stores, and carried in
	# 0.38 playtest: a village nobody lives in is anyone's who reaches it (a passer-by moves
	# straight in; so can you). Shown only where nobody lives, with why not if there's no bed.
	var here_id := String(world.map.place_at(pc.pos).get("id", ""))
	if here_id != "" and world.place_ids.has(here_id) and Places.home_id(world, pc) != here_id and not Newcomer.lives_there(world, here_id):
		var why_not: String = Newcomer.settle_refusal(world, defs, pc)
		var here_label := EventText._place(world, here_id)
		n += 1 if why_not == "" else 0
		if true:
			sheet.heading(here_label)
			sheet.sure_action("Settle here", why_not if why_not != "" else "Nobody lives at %s. Make it your home: a bed, its store, and its fire. (Your old home is left behind.)" % here_label, why_not == "", func():   # 0.69.1: a second tap
				if _command({"type": "settle"}):
					sheet.close())
	n += _raze_rows(pc, back)   # 0.77: a village put to the torch; a razed one's ground salted
	# 0.39: a feast at a lit hearth at home (systems/comfort.gd), with why not if it can't be.
	var Comfort = load("res://sim/systems/comfort.gd")
	var feast_home := Places.home_area(world, pc)
	if feast_home.has_point(pc.pos) and Comfort.hearth_at(world, defs, feast_home, pc.pos) != null:
		var feast_no: String = Comfort.refusal(world, defs, pc)
		var feast_n: int = Comfort.guests(world, defs, pc, Places.home_id(world, pc), feast_home).size()
		n += 1 if feast_no == "" else 0
		if true:
			sheet.heading("The hearth")
			sheet.action("Hold a feast", feast_no if feast_no != "" else "For the %d here: about a day's food each, as many kinds as the stores give, cooked dishes first. Everyone is glad of it for days, and thinks the better of the others." % feast_n,
					feast_no == "", func():
						if _command({"type": "feast"}):
							sheet.close())
	n += _offer_rows(pc, back)   # 0.81: a shrine beside you (0.87: and a prayer alone there, the chapel gone)
	n += _grave_rows(back)   # 0.45
	for st in world.structures:   # 0.47: a worn building beside you to mend, a ruin to clear (systems/wear.gd)
		if not Dismantle.footprint(defs, st).grow(1).has_point(pc.pos) or Wear.plan_on(world, int(st.id)) != null:
			continue
		var wsid: int = st.id
		var wl := String(defs.get_def("structures", st.type).label).to_lower()
		if Wear.wears(defs, String(st.type)) and Wear.mend_refusal(world, defs, pc, st) == "":
			n += 1
			sheet.heading("The %s · %s" % [wl, Wear.words(Wear.condition(st))])
			sheet.next_icon = Pictures.of(defs, "structure:" + String(st.type))
			sheet.action("Mend the %s" % wl, "Lays it out: then bring %s and work on it (%s)." % [Wear.mend_words(defs, String(st.type)), _duration(int(Wear.mend_hours(defs, String(st.type)) * 60.0))], true, func():
				_command({"type": "mend", "structure": wsid})
				back.call())
		elif Wear.clearable(defs, st) and Wear.clear_refusal(world, defs, pc, st) == "":
			sheet.heading("The %s" % wl)
			sheet.next_icon = Pictures.of(defs, "structure:" + String(st.type))
			sheet.action("Clear the %s away" % wl, "%s of work, and nothing back but the ground." % _duration(int(Wear.clear_hours(defs, st) * 60.0)), true, func():
				_command({"type": "clear_ruin", "structure": wsid})
				back.call())
	var built := []  # 0.23: what stands beside you that you could take down
	for st in world.structures:
		if Dismantle.footprint(defs, st).grow(1).has_point(pc.pos) and Dismantle.refusal(world, defs, pc, st) == "":
			built.append(st)
	n += built.size()
	if not built.is_empty():
		sheet.begin_fold("Take something down (%d)" % built.size(), "dismantle")
		for st in built:
			var sid: int = st.id
			sheet.next_icon = Pictures.of(defs, "structure:" + String(st.type))   # 0.43: a picture in the button
			sheet.action("Take down the %s…" % String(defs.get_def("structures", st.type).label).to_lower(), "Asks first. Half its materials come back.", true, func(): _open_dismantle(sid))
		sheet.end_fold()
	return n   # 0.65 (playtest): no Pack row on Here (the Pack button is beside the pad)


## 0.62: a tent to pitch or strike, a raft to board or step off (systems/tents.gd, rafts.gd);
## how many can be done. Under "Travel", with why not when one is there but can't be.
func _travel_rows(back: Callable) -> int:
	var pc := world.pc_entity()
	var n := 0
	var rows := []   # [label, sub, ok, cmd, icon]
	if Rafts.aboard(pc):
		var boat = Rafts.boat_of(world, pc)
		var bword := Rafts.word(defs, boat)
		var bpic := "structure:" + String(boat.type if boat != null else "raft")
		var lw := Rafts.leave_refusal(world, defs, pc)
		var on_land: bool = not Rafts.water(world, pc.pos)
		var crew_n: int = Rafts.crew_ids(boat).size() if Rafts.at_helm(pc) else 0
		if Rafts.at_helm(pc) and bool(Rafts.cfg(defs, String(boat.type)).get("steers", false)):   # 0.77: a longship holds a heading; 1.1: a coracle too (coracle_heading)
			var hw := Rafts.heading_refusal(world, defs, pc)
			var sailing: bool = pc.action != null and pc.action.type == "walk" and pc.action.has("sail")
			rows.append(["Change heading…" if sailing else "Set a heading…", hw if hw != "" else "Pick a way: it follows the water that way by itself, and stops at a fork, a dead end, or the map's edge.", hw == "", {"open": "heading"}, bpic])
		rows.append(["Step off the %s" % bword, lw if lw != "" else ("It stays here, beached, for you or anyone to take again." if on_land else "Onto the bank beside you; the %s stays moored here for you or anyone to take again." % bword) + (" Your crew step off with you." if crew_n > 0 else ""), lw == "", {"type": "leave_raft"}, bpic])
		if Rafts.at_helm(pc) and Rafts.capacity(defs, boat) > 1:   # 0.77: the crew
			for cid in Rafts.crew_ids(boat):
				var o = world.entities.get(int(cid))
				if o != null:
					rows.append(["Let %s off" % o.name, lw if lw != "" else "Onto the bank beside you; the %s stays with you." % bword, lw == "", {"type": "put_ashore", "of": int(cid)}, bpic])
			var asked := 0
			for o in world.living_people():
				if o.id == pc.id or o.kind != "person" or o.pos == null or Rafts.aboard(o) or maxi(absi(o.pos.x - pc.pos.x), absi(o.pos.y - pc.pos.y)) > 1:
					continue
				var sw := Rafts.seat_refusal(world, defs, pc, o)
				if sw.begins_with("Only your household"):
					continue   # (strangers aren't offered a seat)
				rows.append(["Take %s aboard" % o.name, sw if sw != "" else "The %s carries %d: %d aboard now." % [bword, Rafts.capacity(defs, boat), crew_n + 1], sw == "", {"type": "take_aboard", "of": int(o.id)}, bpic])
				asked += 1
				if asked >= 3:
					break
	else:
		for r in Rafts.beside(world, defs, pc):
			var bw := Rafts.board_refusal(world, defs, pc, r)
			var rword := Rafts.word(defs, r)
			var how := "Then the pad poles it over the water, and a tile up onto a bank to beach it. Your pack comes with you."
			if Rafts.capacity(defs, r) > 1:   # 0.77: a longship
				how = "You take the helm: up to %d more of your household or band can come aboard, there's a hold, and it can be set on a heading." % (Rafts.capacity(defs, r) - 1)
				var coming: Array = Rafts.band_crew(world, defs, pc).slice(0, Rafts.capacity(defs, r) - 1)   # 0.83.1: your band comes aboard with you
				if not coming.is_empty():
					how += " %s come%s aboard with you." % [_and_list(coming.map(func(o): return o.name)), "s" if coming.size() == 1 else ""]
			var theirs := Rafts.owner_for(world, defs, r, pc)   # 0.88: someone else's boat is stolen, with a second tap
			if bw == "" and theirs != "":
				rows.append(["Steal the %s" % rword, "It belongs to %s. Taking it is stealing: whoever of them sees it will think far less of you, and the bold may come at you." % Rafts.owner_words(world, theirs), true,
						{"open": "steal_boat", "raft": int(r.id)}, "structure:" + String(r.type), true])
			else:
				rows.append(["Board the %s" % rword, bw if bw != "" else how, bw == "", {"type": "board", "raft": int(r.id)}, "structure:" + String(r.type)])
			break
	var tents := Tents.carried(defs, pc)
	if not tents.is_empty():
		var pw := Tents.pitch_refusal(world, defs, pc)
		var mins := Tents.minutes(defs, Tents.kind_for(defs, String(tents[0])), false)
		rows.append(["Pitch the tent · %s" % _duration(mins), pw if pw != "" else "Here, where you stand: a bed out of the wind and rain, yours to sleep in. No hearth: make a campfire beside it.", pw == "", {"type": "pitch"}, "item:" + String(tents[0])])
	for t in Tents.beside(world, defs, pc):
		var sw := Tents.strike_refusal(world, defs, pc, t)
		rows.append(["Strike the tent · %s" % _duration(Tents.minutes(defs, String(t.type), true)), sw if sw != "" else "Pack it up again: back in your pack to carry on.", sw == "", {"type": "strike", "structure": int(t.id)}, "structure:" + String(t.type)])
		break
	if rows.is_empty():
		return 0
	sheet.heading("Travel")
	for r in rows:
		n += 1 if bool(r[2]) else 0
		var cmd: Dictionary = r[3]
		var pic := String(r[4])
		sheet.next_icon = UI.icon(defs, pic.substr(5)) if pic.begins_with("item:") else Pictures.of(defs, pic)
		var row_b := sheet.action(String(r[0]), String(r[1]), bool(r[2]), func():
			if String(cmd.get("open", "")) == "steal_boat":   # 0.88: the second tap
				_open_steal_boat(int(cmd.raft))
				return
			if cmd.has("open"):   # 0.77: the heading's compass
				_open_heading()
				return
			if _command(cmd):
				if String(cmd.type) == "board":   # 0.83.1: your band comes aboard with you (Rafts.band_aboard)
					var crew: Array = Rafts.crew_ids(Rafts.boat_of(world, world.pc_entity())).map(func(i): return world.entities[int(i)].name if world.entities.has(int(i)) else "")
					crew = crew.filter(func(nm): return nm != "")
					if not crew.is_empty():
						hud.toast("%s come%s aboard." % [_and_list(crew), "s" if crew.size() == 1 else ""], Palette.TEXT, 4.0)
				if String(cmd.type) in ["pitch", "strike"]:
					sheet.close()
					_begin()
				else:
					back.call())
		if r.size() > 5 and bool(r[5]):
			Sheet.tint(row_b, Palette.DANGER)
	return n


## 0.88 (playtest: "If I try to take someone else's longship or other water craft and they see it,
## they should become hostile or at least dislike me very much"): the second tap, as a store's
## (`_open_steal`): whose it is, who is watching and what they will do, "Leave it" first.
func _open_steal_boat(sid: int) -> void:
	var pc := world.pc_entity()
	var r = null
	for b in Rafts.beside(world, defs, pc):
		if int(b.id) == sid:
			r = b
	var theirs := Rafts.owner_for(world, defs, r, pc) if r != null else ""
	if theirs == "":
		_open_do()
		return
	var bword := Rafts.word(defs, r)
	sheet.open("Steal the %s?" % bword)
	sheet.note("It belongs to %s, and it isn't yours." % Rafts.owner_words(world, theirs), Palette.TEXT)
	var w := Theft.watchers(world, theirs, Vector2i(int(r.pos[0]), int(r.pos[1])), pc.id, Rafts.keepers(world, theirs))
	var seen: Array = w[0]
	if not seen.is_empty():
		var fight: Array = seen.filter(func(m): return Theft.reaction(world, defs, m) == "fights")
		sheet.note("%s %s watching, and will think far less of you for it; word will get round." % [Work.list_words(seen.map(func(m): return m.name)), "is" if seen.size() == 1 else "are"], Palette.DANGER)
		if not fight.is_empty():
			sheet.note("%s won't stand for it: they'll come at you." % Work.list_words(fight.map(func(m): return m.name)), Palette.DANGER)
	elif not (w[1] as Array).is_empty():
		sheet.note("Nobody is close enough to see, but %s %s about. They'll miss it at once and suspect you." % [
				Work.list_words((w[1] as Array).map(func(m): return m.name)), "is" if (w[1] as Array).size() == 1 else "are"], Palette.HEARTH)
	else:
		sheet.note("Nobody is awake to see. They'll find it gone, and won't know who.", Palette.MUTED)
	sheet.nav("Leave it", "Build one, or ask, instead.", true, _open_do)
	var deed := sheet.sure_action("Steal it", "", true, func():
		if _command({"type": "board", "raft": sid, "steal": true}):
			sheet.close()
		else:
			_open_do())
	Sheet.tint(deed, Palette.DANGER)
	sheet.fit()


## 0.77: a longship's heading: round a compass, Hold in the middle (systems/rafts.gd). 0.84: north,
## south, east and west only.
func _open_heading() -> void:
	var pc := world.pc_entity()
	sheet.open("Set a heading")
	sheet.note("The boat follows the water the way you pick, by itself, round bends and down the branch nearest your heading. It stops at a dead end, at a fork it can't choose between, or at the map's edge. Let time run to sail.", Palette.MUTED)
	var grid := GridContainer.new()
	grid.columns = 3
	grid.add_theme_constant_override("h_separation", 6)
	grid.add_theme_constant_override("v_separation", 6)
	for dy in [-1, 0, 1]:
		for dx in [-1, 0, 1]:
			var d := Vector2i(dx, dy)
			if dx != 0 and dy != 0:   # 0.84 (boats; the designer: "N/S/E/W only (diagonals break too often)")
				var gap := Control.new()
				gap.size_flags_horizontal = Control.SIZE_EXPAND_FILL
				grid.add_child(gap)
				continue
			var words: String = "Hold" if d == Vector2i.ZERO else _cap(Rafts.heading_words(dx, dy))
			var b := UI.button(words, func():
				if d == Vector2i.ZERO:
					_apply({"type": "stop"})
					sheet.close()
					return
				var why := _apply({"type": "set_heading", "dx": d.x, "dy": d.y})
				if why != "":
					hud.toast(why, Palette.MUTED, 3.0)
					return
				sheet.close()
				_begin())
			b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			b.custom_minimum_size.y = 64
			if d == Vector2i.ZERO and not (pc.action != null and pc.action.type == "walk" and pc.action.has("sail")):
				b.disabled = true
			grid.add_child(b)
	sheet.add(grid)
	sheet.fit()


## 0.45: what the Here tab offers about the dead and their graves; returns how many can be done.
func _grave_rows(back: Callable) -> int:
	var pc := world.pc_entity()
	var n := 0
	if pc.ai.has("carrying"):
		var cd: Dictionary = defs.get_def("structures", String(pc.ai.carrying.type))
		var why: String = Graves.set_down_refusal(world, defs, pc)
		var under = Graves.buried_in(world, pc.ai.carrying)
		sheet.heading("Carrying")
		n += 1 if why == "" else 0
		sheet.next_icon = Pictures.of(defs, "structure:" + String(pc.ai.carrying.type))
		sheet.action("Set the %s down here" % String(cd.label).to_lower(), why if why != "" else ("%s's grave stands where you are." % under.name if under != null else "It stands where you are."), why == "", func():
			_command({"type": "set_down"})
			back.call())
	var dead_here: Array = Graves.the_dead_here(world, pc)
	var headed := false
	if dead_here.size() >= 2:   # 0.45 (the player, after a century's skip: "OH GOD SO MANY CORPSES"): one tap for all of them
		var why_all: String = Graves.see_to_refusal(world, pc)
		if true:
			n += 1 if why_all == "" else 0
			sheet.heading("The dead")
			headed = true
			sheet.next_icon = Pictures.of(defs, "structure:headstone")
			sheet.action("Lay the dead here to rest (%d)" % dead_here.size(), why_all if why_all != "" else "A grave for each of the %d in rows in the burial ground: headstones while your stone and the home's last (%s each), wooden markers after." % [dead_here.size(), Building.materials_words(defs, _inputs(defs.get_def("structures", "headstone")))], why_all == "", func():
				var before := dead_here.size()
				if _command({"type": "see_to_dead"}):
					hud.toast("%d graves laid in the burial ground: the chore board has them, and Do → Work on it there." % (before - Graves.the_dead_here(world, world.pc_entity()).size()), Palette.GOOD, 7.0)
				back.call())
	for body in Graves.bodies_beside(world, pc):
		var bid: int = body.id
		var ready := false
		for kind in Graves.markers(defs):
			ready = ready or Graves.lay_refusal(world, defs, pc, body, kind) == ""
		n += 1 if ready else 0
		if not headed:
			sheet.heading("The dead")
			headed = true
		sheet.nav("%s · lay them to rest" % body.name, "Died of %s. A headstone of stone, or a wooden marker." % EventText.died_of_who(world, defs, body), true, func(): _open_talk(world.entities[bid]))
	for st in world.structures:
		if not Graves.movable(defs, st) or not Rect2i(st.pos[0], st.pos[1], 1, 1).grow(1).has_point(pc.pos):
			continue
		var why: String = Graves.pick_up_refusal(world, defs, pc, st)
		var gs: Dictionary = st
		var under = Graves.buried_in(world, st)
		n += 1 if why == "" else 0
		sheet.next_icon = Pictures.of(defs, "structure:" + String(st.type))
		sheet.action("Pick up %s" % (("%s's %s" % [under.name, String(defs.get_def("structures", st.type).label).to_lower()]) if under != null else "the " + String(defs.get_def("structures", st.type).label).to_lower()),
				why if why != "" else "Carry it to where it should stand, then Do → Set it down.", why == "", func():
			_command({"type": "pick_up", "structure": int(gs.id)})
			back.call())
	return n


## "While you were away": what home (0.51: whichever village it is) did since the player left it.
func _show_away_card(since: int, heading := "Home again") -> void:
	_stop_time()
	sheet.close()
	var all: PackedStringArray = AwaySummary.lines(world, defs, since)
	var lines := []
	for i in range(1, all.size()):
		lines.append(["", all[i]])
	if lines.is_empty():
		# 0.99.1 (perf test, the designer's world: "Back in Broadwold" after 347 days, two births, a
		# village founded, and people moving said "All is as you left it"): the summary is of the
		# player's home, which isn't on another land. There, what the land's history kept instead.
		var told := []
		for ev in world.homestead_history:
			if int(ev.t) >= since and String(ev.kind) != "caught_up":
				var t := EventText.sentence(ev, world, defs)
				if t != "":
					told.append(t)
		for t in told.slice(maxi(0, told.size() - AWAY_LAND_LINES)):
			lines.append(["", t])
		if told.size() > AWAY_LAND_LINES:
			lines.append(["", "And %d more in the history." % (told.size() - AWAY_LAND_LINES)])
	if lines.is_empty():
		lines.append(["", "All is as you left it."])
	season_card.open(Clock.season(world.time, defs.config.calendar), heading, all[0] if not all.is_empty() else "", lines, true, "Good to be back")


const AWAY_LAND_LINES := 6   # 0.99.1: the most of a land's history the coming-back card tells


var season_card: SeasonCard
var _idle_frames := 0
var _warming := true
var _season_seen := ""     # the season the screen last showed; "" until the first frame of a world
var _season_due := ""
var _sky_seen := ""      # a season that turned while asleep, to announce on waking

## 0.29 (playtest: "cool visually-appealing 'Spring has arrived' screens, with some info on
## what that means"): the borders change with the season, and a turn of the season while
## playing is announced with what to be doing.
func _season_watch() -> void:
	var now: String = Clock.season(world.time, defs.config.calendar)
	if now != _season_seen:
		var first := _season_seen == ""
		_season_seen = now
		SeasonFrame.set_season(get_tree(), now)
		if not first and not world.skipping:
			_season_due = now
	var sky: String = Weather.sky(world, defs)   # 0.31: the day's weather, said once when it turns (0.61: and when rain turns to snow or back)
	if sky != _sky_seen:
		var said := _sky_seen != ""
		var was := _sky_seen
		_sky_seen = sky
		if said and not world.skipping:
			match sky:
				"rain":
					hud.toast("The snow has turned to rain." if was == "snow" else "Rain today: out in it you'll feel the cold sooner. A roof or a reed cape keeps it off.", Palette.TEXT, 5.0)
				"storm":
					hud.toast("A storm: stay under a roof if you can, or keep close to a fire.", Palette.DANGER, 5.0)
				"snow":
					hud.toast("The rain has turned to snow." if was == "rain" else "Snow is falling.", Palette.TEXT, 4.0)
	if _season_due != "" and not _sleeping and not world.skipping and world.pc_entity().alive and not season_card.visible:
		var s := _season_due
		_season_due = ""
		_stop_time()
		var cal: Dictionary = defs.config.calendar
		season_card.open(s, "%s has arrived" % s.capitalize(), "Year %d · %d days of %s" % [Clock.year(world.time, cal), int(cal.season_days), s], _season_words(s))


const SEASON_ADVICE := {
	"spring": "The cold has let go and the stores are at their lowest. What goes in the ground now is what you eat in autumn: dig a field, sow it, and tend it every few days.",
	"summer": "Long warm days: build, cut hay, fish, and dry what you can't eat fresh. A field sown now still has time to come in.",
	"autumn": "Bring in the harvest and lay food by for winter: dry it, stack firewood, make warm clothes. Nothing sown now will ripen.",
	"winter": "Nothing grows and little can be gathered. Live off the store, keep the fires fed, and stay near them: the cold bites outdoors even in a good cloak.",
}

## What a season means, from the data: its weather, what can be sown, what the land gives
## and no longer gives, what is abroad. [[heading, text], ...] for the season card.
func _season_words(s: String) -> Array:
	var cal: Dictionary = defs.config.calendar
	var seasons: Array = cal.seasons
	var before: String = seasons[(seasons.find(s) + seasons.size() - 1) % seasons.size()]
	var out := [["", String(SEASON_ADVICE.get(s, ""))]]
	var temps: Array = Climate.temperature(world, defs).get(s, [])   # 1.0: the live land's band
	if temps.size() == 2:
		out.append(["Weather", "Around %d°C before dawn, %d°C in the afternoon.%s" % [int(temps[0]), int(temps[1]), " Cold enough to need a fire." if float(temps[1]) < 0.0 else ""]])
	var sow := PackedStringArray()
	var gives := PackedStringArray()
	var gone := PackedStringArray()
	for pid in defs.ids("processes"):
		var d: Dictionary = defs.get_def("processes", pid)
		var when: Array = d.get("requires", {}).get("season", [])
		if when.is_empty():
			continue
		if d.has("plants"):
			if s in when:
				sow.append(String(defs.get_def("crops", String(d.plants)).label).to_lower())
		elif String(d.get("kind", "")) == "gather":
			var thing := ""
			for o in d.get("outputs", []):
				thing = String(defs.get_def("items", o.item).label).to_lower()
				break
			if thing == "":
				continue
			if s in when and not thing in gives:
				gives.append(thing)
			elif not s in when and before in when and not thing in gone:
				gone.append(thing)
	out.append(["Sowing", ("Time to sow: %s." % Words.and_list(sow)) if not sow.is_empty() else "Nothing can be sown."])
	if not gives.is_empty():
		out.append(["The land gives", _cap(Words.and_list(gives)) + ", besides what is there all year."])
	if not gone.is_empty():
		out.append(["Over until next year", _cap(Words.and_list(gone)) + "."])
	var abroad := PackedStringArray()
	for aid in defs.ids("animals"):
		var a: Dictionary = defs.get_def("animals", aid)
		if s in a.get("spawn", {}).get("seasons", []):
			abroad.append(String(a.get("label", aid)).to_lower())
	if not abroad.is_empty():
		out.append(["In the wild", _cap(Words.and_list(abroad)) + "."])
	var year := _year_words(s, seasons[(seasons.find(s) + 1) % seasons.size()])   # 0.50: lean and good years (sim/systems/years.gd)
	if year != "":
		out.append(["The year", year])
	var herd := _herd_words(s, seasons[(seasons.find(s) + 1) % seasons.size()])   # 0.35: hens starved unwarned
	if herd != "":
		out.append(["Your animals", herd])
	return out


## 0.50: on the season card, how this season is turning out and what the signs say of the next
## (sim/systems/years.gd): "" in an ordinary run of seasons.
func _year_words(s: String, next: String) -> String:
	var bits := PackedStringArray()
	var now := Years.word(defs, Years.now(world, defs))
	var land := roundi(Years.land_mult(world, defs) * 100.0)
	var cold := Years.cold_c(world, defs)
	if now == "lean":
		bits.append("A lean %s: the wild gives about %d%% of an ordinary year's, harvests the same%s." % [s, land, (", and it is some %d°C colder" % roundi(-cold)) if cold <= -1.0 else ""])
	elif now == "good":
		bits.append("A kind %s: the wild gives about %d%% of an ordinary year's, and harvests the same%s." % [s, land, (", and it is some %d°C milder" % roundi(cold)) if cold >= 1.0 else ""])
	var soon := Years.word(defs, Years.next(world, defs))
	if soon != "":
		bits.append(NewsText.year_words(soon, next))
	return " ".join(bits)


## 0.35 (the player's hens starved in winter: hay was in the store, and hens eat barley): on the
## season card, what the herd at home wants for the coming stretch without grazing.
## 0.54.2: the chore board's own line (`FeedWords.winter`, always shown here), so the card and the
## board never disagree; what the player carries of the feed is said after it (the day step
## feeds from the stores only).
func _herd_words(_s: String, _next: String) -> String:
	var pc := world.pc_entity()
	var home := Places.home_id(world, pc)
	if home == "" or Places.is_group_home(home):
		return ""
	var w: Array = FeedWords.winter(world, defs, home, true)
	if String(w[0]) == "":
		return ""
	var carried := PackedStringArray()
	for p in Livestock.feed_pools(world, defs, home).pools:
		for item in p.items:
			var n := Inventory.count(pc.inventory, item)
			if n > 0:
				carried.append("%d %s" % [n, FeedWords.item_words(defs, [item])])
	return String(w[0]) + ((" You carry %s besides." % Words.and_list(carried)) if not carried.is_empty() else "")


## Talking to someone: who they are to you, what they're doing, and what you can ask.
## ", an elf" for a person who isn't of the default people, "" otherwise (the peoples).
func _people_words(e) -> String:
	if e == null or e.kind != "person" or String(e.people) == "" or String(e.people) == Peoples.default_id(defs):
		return ""
	return ", " + Peoples.one(defs, e)


## 0.94 (the designer: a person's culture "beside their people", e.g. "Elf · Norse"): their people
## and the naming culture their name is of (systems/tongues.gd), for the Talk and Character sheets.
func _folk_line(e) -> String:
	if e == null or e.kind != "person":
		return ""
	var bits := PackedStringArray()
	if Peoples.label(defs, e) != "":
		bits.append(Peoples.label(defs, e))
	if not Tongues.ids(defs).is_empty():
		bits.append(Tongues.label(defs, Tongues.of_person(defs, e)))
	return " · ".join(bits)


## Where a lasting change comes from, in words: "being an elf" for a people's.
func _source_words(src: String) -> String:
	if src.begins_with(Peoples.SOURCE) and defs.has("peoples", src.trim_prefix(Peoples.SOURCE)):
		return "being %s" % String(defs.get_def("peoples", src.trim_prefix(Peoples.SOURCE)).one)
	if src == Bent.FRUGAL:   # 0.60: home's ways (living off the land)
		return "living off the land, as they do at home"
	if src.begins_with(Aims.SOURCE) and defs.has("goals", src.trim_prefix(Aims.SOURCE)):   # 0.84: a purpose reached (the raw source showed before)
		return "having reached %s" % String(defs.get_def("goals", src.trim_prefix(Aims.SOURCE)).get("label", "")).to_lower()
	return src


## 0.62.1: what you could give someone, a row each (Talk → Give something).
func _open_gifts(who) -> void:
	if _sleeping or not world.pc_entity().alive or who == null or not who.alive:
		return
	var pc := world.pc_entity()
	sheet.open("Give to %s" % who.name)
	var near: bool = (who.pos - pc.pos).length() <= 1.5
	var who_id: int = who.id
	var gifts := Kindness.gifts(world, defs, pc, who)
	if gifts.is_empty():
		sheet.note("Nothing you carry that %s would take as a gift." % who.name, Palette.MUTED)
	# (playtest: "put stuff I'm wearing in a collapsed group so I don't have to scroll"): what you'd
	# have to take off or put down to give is folded away below the rest
	var spare := []
	var on_you := []
	for g in gifts:
		# 0.84 (folk; the designer's pull: a worn fine hide cloak was an ordinary row, and given, because
		# a new plain cloak in the pack meant giving it left no slot bare): anything worn or held now is
		# folded, spares or no (_held_mark: what the sim wears and wields, Needs.worn / Arms.hand / Tools.held)
		(on_you if _worn_or_held(pc, String(g[0]), int(g[3])) else spare).append(g)
	for g in spare + on_you:
		if not on_you.is_empty() and g == on_you[0]:
			sheet.begin_fold("What you're wearing or holding (%d)" % on_you.size(), "gift:worn")
		var item: String = g[0]
		var warmth: float = g[2]
		var g_sub: String = "Walk over first." if not near else "A gift: %s. Each one means a little less while the last is remembered." % (
				"it would mean something" if warmth >= 3.0 else "a small thing" if warmth >= 1.0 else "it would hardly register")
		var g_q: int = int(g[3])  # 0.30: a good or fine one is its own row, and means more
		sheet.next_icon = UI.icon(defs, item)   # 0.43: the gift, pictured
		var g_bare := _gives_last_worn(pc, item, g_q, 1)   # 0.58: the one you wear or hold, said
		if g_bare == "" and _worn_or_held(pc, item, g_q):
			g_bare = _worn_words(pc, item, g_q)   # 0.84 (folk): worn with a spare beside it, said too
		if g_bare != "":
			g_sub = "%s %s" % [_cap(g_bare) + ".", g_sub]
		var g_en: String = _en_id({"en": g[4]}) if g.size() > 4 and not g[4].is_empty() else ""   # 0.64: an enchanted one is its own row
		var g_mark: String = _en_mark({"en": g[4]}) if g_en != "" else ""
		sheet.action("Give %s%s (you have %d)%s" % [Quality.words(defs, item, g_q), g_mark, int(g[1]), _held_mark(pc, item, g_q)], g_sub, near, func():
			if _command({"type": "gift", "of": who_id, "item": item, "q": g_q, "en": g_en}):
				hud.toast("%s takes the %s." % [who.name, Quality.words(defs, item, g_q)], Palette.GOOD, 3.0)
			_open_gifts(world.entities[who_id]))
	if not on_you.is_empty():
		sheet.end_fold()
	sheet.nav("Back to %s" % who.name, "", true, func(): _open_talk(world.entities[who_id]))
	sheet.fit()


func _open_talk(who) -> void:
	if _sleeping or not world.pc_entity().alive:
		return
	_stop_time()
	var pc := world.pc_entity()
	sheet.open(who.name)
	sheet.min_frac = 1.0   # 0.91 (the designer: "NPC sheets take the whole screen; at the moment about a third"): up to the top bar, however little they say
	var ties := PackedStringArray()
	for b in Social.bonds_between(world, pc.id, who.id):
		ties.append(defs.get_def("bonds", b.type).label.to_lower())
	var age: int = (world.time - who.born) / Clock.year_seconds(defs.config.calendar)
	var regard: float = Social.opinion(world, who.id, pc.id)
	var heads := Places.home_id(world, who) if who.alive else ""   # 0.83.3 (playtest: "How do I tell who lindenthorpes head is")
	heads = (" Head of %s." % EventText._place(world, heads)) if heads != "" and Places.head_of(world, defs, heads) == who else ""
	sheet.note("%d%s.%s%s%s" % [age, (" · " + _folk_line(who)) if _folk_line(who) != "" else _people_words(who), heads, (" Your " + Words.and_list(ties) + ".") if not ties.is_empty() else "", "" if who.alive else " " + _opinion_words(regard) + "."], Palette.TEXT, Pictures.figure(world, defs, who))
	if who.alive and _unwell_words(who) != "":   # 0.91 (the designer: an unwell NPC's sheet "says what's wrong near the top, in red")
		sheet.note(_unwell_words(who), Palette.DANGER)
	if who.alive and who.kind == "person":
		_portrait(who)   # 0.97 (the designer: the large picture in their gear, as your own sheet has)
	# 0.16 (playtest: "talking to Maud doesn't seem to increase friendship"): it did, three a
	# chat, but the words only change at 5, 30 and 60. The number, and how far to a friend.
	# 0.39: one row, the number on a bar, the words under it; a tap says how it grows.
	if who.alive:
		var friends: bool = not Social.bonds_between(world, pc.id, who.id, "friend").is_empty()
		var to_friend: String = "" if friends or regard >= Requests.FRIEND_OPINION else " · a friend at %d, if you ask" % int(Requests.FRIEND_OPINION)
		# 0.46 (playtest: "add a visual regard bar so I can see how well liked I am by that
		# person"): a bar from dislike on the left to warmth on the right, filled from the
		# middle, coloured by how it stands, ticked where a friend and the close begin; the
		# number is in the card a tap or a hold opens.
		sheet.balance("Regard", "%d" % roundi(regard), regard / 100.0, _opinion_words(regard) + to_friend,
				"What %s thinks of you, from -100 to 100: %d, %s.%s Chats, favours, gifts, a hand with their work, and keeping your word raise it; a broken word, theft, and a cold shoulder lower it, and it fades when you don't see each other. The closer they are to you, the more of themselves they show." % [who.name, roundi(regard), _opinion_words(regard).to_lower(),
				(" At %d they'd be a friend, if you ask." % int(Requests.FRIEND_OPINION)) if to_friend != "" else ""],
				_regard_colour(regard), [Requests.FRIEND_OPINION / 100.0, KNOW_CLOSE / 100.0],
				"Thinks of you: %d" % roundi(regard))   # 0.62: the number on the row, said so it can't be read as an age
	var who_story: int = who.id
	if not who.alive:
		sheet.note("Dead: died of %s." % EventText.died_of_who(world, defs, who))
		sheet.nav("Their story", "", true, func(): _open_story(who_story))
		sheet.nav("Their family", "Parents, grandparents, brothers and sisters, partners, children.", true, func(): _open_family(who_story))
		_lay_rows(who)
		sheet.fit()
		return
	var seen := []   # 0.31+: what you can tell of them, by how close you are; 0.39: as chips
	for line in _insight(who, regard):
		seen.append({"text": String(line[2]) if line.size() > 2 else String(line[0]), "colour": line[1], "title": who.name, "body": String(line[0])})
	var known_as := Aims.title(defs, who)   # 0.76: what they've reached in life, known to all
	if known_as != "":
		seen.push_front({"text": known_as, "colour": Palette.GOOD, "title": who.name, "body": "%s is known as %s, for what they've reached in life." % [who.name, known_as]})
	elif Apprentice.title(defs, who) != "":   # 0.99: an apprenticeship's title, until a reached aim gives a better
		seen.push_front({"text": Apprentice.title(defs, who), "colour": Palette.GOOD, "title": who.name, "body": "%s was %s, before they set out on their own." % [who.name, Apprentice.title(defs, who)]})
	# 0.91 (the designer: "add section headers and breaks"): About them, then kindness, then Ask
	sheet.heading("About %s" % who.name)
	sheet.chips(seen)
	_worships_row(who)   # 0.91 (the designer: "Worships: <icon> <God>"; it was a chip among the rest)
	if _mood_known(who, regard):   # 0.80: their mood and what's weighing on it
		var wm := Needs.mood(defs, who)
		var low := int(defs.config.person.break_below_mood)
		sheet.stat("Mood", str(roundi(wm)), wm / 100.0, "%s%s" % [_mood_word(wm).to_lower(), " · in a bad spell" if who.in_break else ""],
				"%s: %d of 100 (%s). Below %d a bad spell becomes possible: for some hours they look after themselves and nothing else.%s" % [who.name, roundi(wm), _mood_word(wm), low,
				" A calming eases a bad spell." if who.in_break else ""],
				Palette.GOOD if wm >= 50.0 else (Palette.HEARTH if wm >= float(low) else Palette.DANGER))
		sheet.chips(_mood_weighing(who))
		_calm_row(who)
	var greet: Array = ReputeText.greeting(world, defs, who, pc)   # 0.59: a stranger who has heard of you says so
	if not greet.is_empty():
		sheet.note("%s: %s" % [who.name, String(greet[0])], Palette.GOOD if bool(greet[1]) else Palette.DANGER)
	sheet.icon_groups(_gear_groups(who, false, regard >= KNOW_FRIEND))   # 0.39: worn and in hand, as icons
	_magic_row(who)   # 0.69.1: what makes them sparkle
	if regard >= KNOW_FRIEND and _too_thin(who) != "":
		sheet.note(_too_thin(who), Palette.HEARTH)
	var who_home := Places.home_id(world, who)
	if who_home != "" and not Places.is_group_home(who_home) and Bent.words(world, defs, who_home) != "":   # 0.54: their village's ways, known to all
		sheet.note(Bent.words(world, defs, who_home), Palette.MUTED)
	if who_home != "" and Covenant.words(world, who_home) != "":   # 0.84: what their village keeps, in plain words
		sheet.note("%s: \"%s\"" % [who.name, Covenant.words(world, who_home)], Palette.HEARTH)
	for r in Bent.said_by(world, defs, who):   # 0.54: what they grumble at, or are glad of, said to anyone
		sheet.note("%s %s." % [who.name, String(r[1])], Palette.HEARTH if String(r[0]) == "g" else Palette.GOOD)
	if not Sally.band_of(world, pc, who).is_empty():
		_sally_rows(Sally.band_of(world, pc, who), func(): sheet.close())   # 0.66: one of the band whose demand was refused
	_aid_talk(who)   # 0.80: one of a band sent to help your place: their orders, up where they're seen (sim/systems/defend.gd)
	var far_note := _far_note(who)   # 0.19: one of a band that hunger drove out of a far place; 0.59: only them
	if far_note != "":
		sheet.note(far_note, Palette.HEARTH if _far_refugee(who) else Palette.MUTED)
	if who.ai.has("trader"):  # slice 7: where they're from, and how long they're here
		sheet.note(EventText.trader_words(world, defs, who), Palette.HEARTH)
	# 0.41 (playtest: "I need to be able to see what stance they have set"): how they fight,
	# and a tap to ask them to fight differently. 0.91 (the designer: their traits "go above 'Do them a
	# kindness'"): who they are comes with what you can tell of them, before what you can do for them.
	var close_enough: bool = _knows_how_they_fight(who)   # 0.45: a friend's nature and ways, not a stranger's
	if who.kind == "person" and who != pc and who.alive and close_enough:   # 0.41: who they are (systems/traits.gd)
		var Traits = load("res://sim/systems/traits.gd")
		var tchips := []
		for t in Traits.of(defs, who):
			var td: Dictionary = Traits.def_of(defs, t)
			tchips.append({"text": String(td.get("label", t)), "colour": Palette.HEARTH, "title": String(td.get("label", t)), "body": PlainNotes.of(String(td.get("notes", "")))})
		if not tchips.is_empty():
			sheet.chips(tchips)
		# 0.46 (learning): what their nature draws them to learn (systems/leanings.gd)
		var leans: String = load("res://sim/systems/leanings.gd").words(defs, who)
		if leans != "":
			sheet.note("Leans to %s: picks them up quickly, and gives a spare hour to them." % leans, Palette.MUTED)
	if who.kind == "person" and who != pc and close_enough:
		var st_who = who
		sheet.nav("Fights: %s · %s" % [_cap(_stance_label("intents", String(who.stance.get("intent", "defensive")))), _cap(_stance_label("methods", String(who.stance.get("method", "melee"))))],
				Stances.preferred(world, defs, who).why if not who.ai.has("stance_asked") else "As you asked.", true, func(): _open_their_stance(st_who))
	if who.kind == "person" and who != pc and who.alive:
		_following_row(who, close_enough)
	sheet.nav("Their story", "What they have done and been through.", true, func(): _open_story(who_story))
	sheet.nav("Their family", "Parents, grandparents, brothers and sisters, partners, children.", true, func(): _open_family(who_story))   # 0.45
	var near: bool = (who.pos - pc.pos).length() <= 1.5
	if not near:
		# 0.31+ (playtest: "still no 'call someone over' option that I can see"): right here.
		var call_id: int = who.id
		sheet.action("Call %s over" % who.name, "Walk over to %s to ask them anything, or call them: they come if they think well enough of you." % who.name, true, func():
			_command({"type": "call", "target": call_id})
			sheet.close())
	if Rouse.asleep(who):   # 0.45: a sleeper can be shaken awake (for a raid, above all)
		var wake_id: int = who.id
		var w_why: String = Rouse.refusal(world, pc, who)
		var danger: bool = Rouse.danger(world, defs, who)
		sheet.action("Wake %s" % who.name, w_why if w_why != "" else ("Danger about: they'll be glad of it, and face it by how they fight." if danger
				else "They'll wake as tired as they are, and think a little less of you for it with nothing amiss."), w_why == "", func(): _wake_one(wake_id))
		var others: int = Rouse.sleepers(world, defs, pc).size()
		if others > 1 and Places.home_id(world, who) == Places.home_id(world, pc):
			sheet.action("Rouse the house (%d asleep)" % others, "A shout that wakes every sleeper of the household within earshot.", true, func():
				_rouse()
				sheet.close())
	var who_id: int = who.id
	# 0.16: favours (what they need or are about, handed over for nothing) and gifts (made things).
	var favours := Kindness.favours(world, defs, pc, who)
	var gifts := Kindness.gifts(world, defs, pc, who)
	if not favours.is_empty() or not gifts.is_empty():
		sheet.heading("Do them a kindness")
	for f in favours:
		var what: String = f.id
		var f_why: String = String(f.why) if near else "Walk over first."
		sheet.next_icon = _favour_icon(what)   # 0.43: what's handed over, pictured
		sheet.action(f.label, f.sub if f_why == "" else f_why, f_why == "", func():
			if _command({"type": "favour", "of": who_id, "what": what}):
				hud.toast("%s is glad of it." % who.name, Palette.GOOD, 3.0)
			_open_talk(who))
	if not gifts.is_empty():
		# 0.62.1 (playtest: "'Do them a kindness' lists a Give row for every worn/held item (6+ long
		# rows) before Trade; Trade is far down"): the gifts are one row, their own page
		sheet.next_icon = UI.icon(defs, String(gifts[0][0]))
		sheet.nav("Give something", "Walk over first." if not near else "%d thing%s you carry that %s would take as a gift." % [gifts.size(), "" if gifts.size() == 1 else "s", who.name], near, func(): _open_gifts(world.entities[who_id]))
	sheet.heading("Ask")
	_join_rows(who, near)   # 0.67: your band (sim/systems/trip.gd)
	_camp_rows().talk_rows(who, near)   # 0.92: your band for good
	_pact_row(who, near)   # 0.69: pacts with their village, if they head it (sim/systems/pacts.gd)
	# 0.38: what's going round (sim/systems/news.gd): a stranger tells a little, a friend all of it
	var new_n := _news_new_from(who)
	sheet.action("Ask what's new" + (" (%d you haven't heard)" % new_n if new_n > 0 and regard >= News.TELL_ALL_AT else ""),
			"Walk over first." if not near else ("They'll tell you what's going round, and what things cost where they live." if new_n > 0 or Places.home_id(world, who) != "" else "Nothing you haven't heard."), near, func():
		_command({"type": "ask_news", "of": who_id})
		_after_asking(who_id))
	_service_rows(who, near)   # 0.59: services (sim/systems/services.gd)
	# 0.40 (playtest: "Make sure I can treat people in other villages... Travelling healer"):
	# anyone hurt or sick, if you know medicine; outside your household they thank you for it.
	# 0.91.1: shown whenever something is still untreated; too late, it says so and what still helps
	if who != pc and _needs_treatment(who):
		var t_id: int = who.id
		var knows: bool = float(pc.skills.get("medicine", 0.0)) >= 1.0
		var t_why: String = "You'd need to know some medicine." if not knows else (_too_late_words(who) if not _in_time_to_treat(pc, who) else ("Walk over first." if not near else ""))
		var theirs: bool = Places.home_id(world, who) != Places.home_id(world, pc)
		sheet.action("Treat %s" % who.name, t_why if t_why != "" else ("In time, it passes.%s" % (" They'll be grateful." if theirs else "")), t_why == "", func():
			var err := _apply({"type": "treat", "target": t_id})
			if err != "":
				hud.toast(err, Palette.TEXT)
			else:
				dirty = true
			_open_talk(world.entities[t_id]))
	_give_remedy_rows(who, near)   # 0.46
	if Poison.knows(who) and not Poison.knows(pc) and Social.opinion(world, who.id, pc.id) >= Poison.TEACH_REGARD and float(pc.skills.get("medicine", 0.0)) >= Poison.LEARN_MEDICINE:
		# 0.46: only someone who thinks the world of you, and only to a healer of some skill, lets it show
		sheet.action("Ask about the poisoner's craft", "Walk over first." if not near else "%s knows it, and trusts you enough to teach it." % who.name, near, func():
			var lerr := Commands.apply(world, defs, {"type": "ask_lore", "of": who_id})
			if lerr != "":
				hud.toast(lerr, Palette.TEXT)
			_open_talk(world.entities[who_id]))
	if _needs_treatment(pc) and float(who.skills.get("medicine", 0.0)) >= 1.0:  # slice 3
		sheet.action("Ask for treatment", "Walk over first." if not near else "%s knows medicine. An injury treated in time heals." % who.name, near, func():
			_ask_treatment(who_id)
			sheet.close())
	if Contagion.carrying(defs, who) and not Contagion.kept_apart(world, who):   # 0.50: keep the sick apart (systems/contagion.gd)
		var apart_why := Contagion.apart_refusal(world, defs, pc, who)
		sheet.action("Ask %s to keep apart till well" % who.name, apart_why if apart_why != "" else "What %s has passes on. Kept apart, a fifth as likely to reach the others; lonely for them." % who.name, apart_why == "", func():
			var err := _apply({"type": "keep_apart", "of": who_id})
			if err != "":
				hud.toast(err, Palette.TEXT)
			_open_talk(world.entities[who_id]))
	var cant_cast := []   # 0.91 (the designer: "spells ... you can't do are collapsed")
	for sp in Magic.known_utility(defs, pc):  # magic (slice 4): a mending spell on someone beside you
		var sd: Dictionary = defs.get_def("spells", sp)
		if int(sd.range) <= 0 or not _hurt(who):
			continue
		if Magic.can_cast(world, defs, pc, sp, who) != "":
			cant_cast.append(sp)
			continue
		_cast_on_row(who, sp)
	if not cant_cast.is_empty():
		sheet.begin_fold("Spells you can't cast now (%d)" % cant_cast.size(), "talk:cant_cast")
		for sp in cant_cast:
			_cast_on_row(who, sp)
		sheet.end_fold()
	var recipe_asks := []   # 0.68: a friend's recipes, folded under one row (there can be many)
	var cant_ask := []      # 0.91 (the designer: "actions you can't do are collapsed"): folded at the foot of Ask
	var all_asks: Array = Requests.options(world, defs, pc, who)
	for o in all_asks:
		if String(o[0]).begins_with("teach_recipe:"):
			recipe_asks.append(o)
		elif (String(o[2]) != "" or not near) and String(o[0]) != "trade":
			cant_ask.append(o)
	var folded := false
	for o in all_asks.filter(func(x): return not x in recipe_asks and not x in cant_ask) + cant_ask:
		if o in cant_ask and not folded:
			sheet.begin_fold("Can't ask now (%d)" % cant_ask.size(), "talk:cant_ask")
			folded = true
		var req: String = o[0]
		var why: String = o[2] if near else "Walk over first."
		sheet.next_icon = _request_icon(req)   # 0.43: what's asked for, pictured (none for talk itself)
		if req == "trade":  # slice 5: the offer is made on its own sheet, not by asking
			sheet.nav("Trade", why if why != "" else "What you carry for what %s has." % who.name, why == "", func():
				_open_trade(who))
			continue
		if req.begins_with("buy_animal:") and why == "":   # 0.50.3: bartered for: the trade sheet, with one on the table
			var akey: String = Trade.ANIMAL + req.get_slice(":", 1)
			sheet.nav(o[1], "Barter for it: put what you'd give against it on the trade sheet.", true, func():
				_trade = {"of": who.id, "give": {}, "take": {akey: 1}}
				_open_trade(who))
			continue
		var ask := func():
			var agreed: bool = _command({"type": "ask", "of": who_id, "request": req}) \
					and not world.events.is_empty() and world.events[-1].kind == "reply" and world.events[-1].data.get("kind", "") == "agreed"
			sheet.close()
			if agreed and (req.begins_with("teach") or req == "chat"):
				_begin()
		if req.begins_with("teach_spell:") and Dark.is_art(defs, req.get_slice(":", 1)):   # 0.88: no unlearning it, and no god after
			sheet.sure_action(o[1], why if why != "" else HOLLOW_WARNING, why == "", ask, _request_more(req))
		elif req in SURE_ASKS:   # 0.83.3: a home given up on a yes: a second tap (Rows.sure_press)
			sheet.sure_action(o[1], why if why != "" else String(SURE_ASKS[req]), why == "", ask, _request_more(req))
		else:
			sheet.action(o[1], why, why == "", ask, _request_more(req))  # 0.27: a lesson or a chat agreed to starts at once
	if folded:
		sheet.end_fold()
	if not recipe_asks.is_empty():
		sheet.begin_fold("Ask how to make (%d)" % recipe_asks.size(), "talk:recipes")
		for o in recipe_asks:
			var rreq: String = o[0]
			var rwhy: String = o[2] if near else "Walk over first."
			sheet.next_icon = _request_icon(rreq)
			sheet.action(o[1], rwhy, rwhy == "", func():
				var agreed: bool = _command({"type": "ask", "of": who_id, "request": rreq}) \
						and not world.events.is_empty() and world.events[-1].kind == "reply" and world.events[-1].data.get("kind", "") == "agreed"
				sheet.close()
				if agreed:
					_begin(), _request_more(rreq))
		sheet.end_fold()
	_offer_teach_rows(who, near)   # 0.82
	_challenge_row(who, near)   # 0.84
	_expel_row(who)   # 0.96
	# 0.50.3 (playtest: "how do I start a fight with a person?"): last, so a thumb working down the
	# rows doesn't land on it; the second tap (`_open_assault`) says who'd see it and what it costs.
	if who.kind == "person" and who != pc:
		var a_why := _attack_refusal(who)
		sheet.action("Attack %s" % who.name, a_why if a_why != "" else "Start a fight with %s. The next sheet says who would see it and what it would cost you." % who.name,
				a_why == "", func(): _open_assault(who_id))
	sheet.fit()


## A spell cast on someone from their Talk sheet (0.91: its own function, for the fold of those that can't be cast now).
func _cast_on_row(who, sp: String) -> void:
	var pc := world.pc_entity()
	var sd: Dictionary = defs.get_def("spells", sp)
	var why := Magic.can_cast(world, defs, pc, sp, who)
	var spell_id: String = sp
	var who_id: int = who.id
	sheet.next_icon = Pictures.spell(defs, sp)   # 0.99 (spade_icon): the spell's own picture
	sheet.action("Cast %s on %s · %s" % [sd.label.to_lower(), who.name, Magic.cost_words(defs, sp)], (why if why != "" else Magic.effect_words(defs, sp)) + _grown_words(pc, sp), why == "", func():
		_command({"type": "cast", "spell": spell_id, "target": who_id})
		sheet.close())


## 0.91 (the designer: unwell people "say what's wrong near the top, in red"): their sicknesses (and how
## far on), their untreated hurts, and a bad drop in HP, in a line; "" when nothing is wrong.
func _unwell_words(e) -> String:
	var bits := PackedStringArray()
	for c in e.conditions:
		var dd: Dictionary = defs.get_def("diseases", String(c.id)) if defs.has("diseases", String(c.id)) else {}
		var sd: Dictionary = Disease.stage_def(defs, c)
		var lab := String(dd.get("label", "a sickness")).to_lower()
		var st := String(sd.get("label", ""))
		bits.append(("%s (%s%s)" % [lab, st, ", treated" if bool(c.get("treated", false)) else ""]) if st != "" else lab)
	for inj in e.injuries:
		if not bool(inj.get("treated", false)):
			bits.append("a %s" % EventText.injury_label(defs, String(inj.get("id", ""))).to_lower())
	if e.hp_max > 0 and e.hp * 2 < e.hp_max:
		bits.append("badly hurt (HP %d of %d)" % [e.hp, e.hp_max])
	return "" if bits.is_empty() else "Unwell: %s." % Words.and_list(bits)


## 0.91 (the designer: "character sheets (incl. NPCs) show 'Worships: <icon> <God>'"): their god's picture
## and name, or no god; green when it is yours too. Nothing where there are no gods (or none known yet).
func _worships_row(o) -> void:
	if Gods.cfg(defs).is_empty() or not o.ai.has(Gods.KEY):
		return
	var pc := world.pc_entity()
	if not faith_known(o):   # 0.92.1: a stranger's god is theirs to tell
		return
	var g := Gods.of(o)
	sheet.note("Worships: %s" % (Gods.label(defs, g) if g != "" else "No god"), Palette.GOOD if g != "" and o != pc and Gods.shared(o, pc) else Palette.TEXT,
			Pictures.stat("god_" + g) if g != "" else null)


## 0.92.1 (the designer: "a stranger's god hidden until regard 10+"): whom someone worships shows once
## they think FAITH_REGARD or more of you, or they are of your household, a friend, a partner or close
## kin (a parent, a child, a brother or sister), or you kept a day of prayer beside them (a `worshipped`
## gathering with both of you, while the log or the history holds it: the one prayer the world records
## you seeing; a prayer alone is not seen by anyone). Otherwise the row is left out. Always your own.
const FAITH_REGARD := 10.0

func faith_known(o) -> bool:
	var pc := world.pc_entity()
	if o == pc or pc == null:
		return true
	if Social.opinion(world, o.id, pc.id) >= FAITH_REGARD:
		return true
	var home := Places.home_id(world, pc)
	if home != "" and Places.home_id(world, o) == home:
		return true
	if not Social.bonds_between(world, pc.id, o.id, "friend").is_empty() or not Social.bonds_between(world, pc.id, o.id, "partner").is_empty():
		return true
	if Couples.kin(world, pc, o):
		return true
	for list in [world.events, world.homestead_history]:
		for ev in list:
			if ev.kind == "worshipped" and ev.who.has(pc.id) and ev.who.has(o.id):
				return true
	return false


## 0.84 (sim/systems/covenant.gd): the head of your own village may be challenged for it, by the test
## its ways set; a confirm card says what the test is.
func _challenge_row(who, near: bool) -> void:
	var pc = world.pc_entity()
	var home := Places.home_id(world, pc)
	if home == "" or who == pc or Places.home_id(world, who) != home or Places.head_of(world, defs, home) != who:
		return
	var why: String = Covenant.challenge_refusal(world, defs, pc, who)
	if why == "" and not near:
		why = "Walk over first."
	var t: Dictionary = Covenant.test_of(world, defs, home)
	var tw: String = Covenant.test_words(defs, t)
	var who_id: int = who.id
	sheet.action("Challenge %s for the headship" % who.name, why if why != "" else "By %s, as %s's ways have it." % [tw, _cap(Villages.name_of(world, home))], why == "", func():
		var head = world.entities.get(who_id)
		if head == null:
			return
		var stake := "Lose, and you'll be thought the less of for it." if String(t.kind) != "fight" else "Lose, and you die."
		_confirm("Challenge %s?" % head.name, "%s\n\n%s Win, and you head %s. %s" % [_cap(tw) + ".", Covenant.test_how(defs, t, head.name), _cap(Villages.name_of(world, home)), stake], "Challenge", func():
			if _command({"type": "challenge_head", "of": who_id}) and String(t.kind) == "fight":
				hud.toast("To the death, then: nobody else will step in, and neither of you may run.", Palette.DANGER, 6.0)
				_begin()))


## 0.96 (the designer: "village leaders should be given the option of kicking people out"): the head of a
## village, on the Talk sheet of one of its grown people, may tell them to leave; a confirm card says what
## it costs (sim/systems/expel.gd). Shown only to the head, for their own village's people.
func _expel_row(who) -> void:
	var pc = world.pc_entity()
	var home := Places.home_id(world, pc)
	if who == pc or who.kind != "person" or home == "" or Places.home_id(world, who) != home or Places.head_of(world, defs, home) != pc:
		return
	var why: String = Expel.refusal(world, defs, pc, who)
	var who_id: int = who.id
	var days := int(Bent.cfg(defs).get("hostile", {}).get("leave_days", 3))
	sheet.next_icon = Pictures.stat("intent_flee")   # (out of the village)
	sheet.action("Tell %s to leave" % who.name, why if why != "" else "Send them from %s: they move out within %d days." % [_cap(Villages.name_of(world, home)), days], why == "", func():
		var o = world.entities.get(who_id)
		if o == null:
			return
		var near: Array = Expel.near_ones(world, o)
		_confirm("Tell %s to leave?" % o.name, "%s moves out of %s within %d days, to wherever will have them. They will think much less of you, and so will %s." % [
				o.name, _cap(Villages.name_of(world, home)), days, ("%d who are close to them" % near.size()) if near.size() != 1 else "the one close to them"],
				"Tell them to leave", func():
			if _command({"type": "expel", "of": who_id}):
				sheet.close()))


## 0.83.3 (the designer: "Change text 'Ask to live here' not 'ask to stay here' and add a double tap
## confirmation"): asks that can't be taken back once they say yes, done only on a second tap, with
## what a yes means under them. (Not "Could I stay the night?": a night's roof is nothing to undo.)
const SURE_ASKS := {"stay": "If they say yes, their village is your home from then on: your old home is left behind."}
## 0.88 (the designer: learning hollow magic must come with a warning: "you can't unlearn it, and it's
## taboo to all gods"): the Talk row's words under "Ask to learn the hollow art", taken on a second tap.
const HOLLOW_WARNING := "You can never unlearn it. Every god holds it taboo: no god will have you, and whatever god you follow now leaves you."


## 0.82 (the designer: "upskill my village"): the Talk sheet's "Offer to teach" fold: only what the
## player could teach them and they lack (systems/tutor.gd), never "already knows". Dark magic is a
## second tap: refused, it costs dearly in their regard and they don't forget it.
func _offer_teach_rows(who, near: bool) -> void:
	var offers: Array = Tutor.options(world, defs, world.pc_entity(), who)
	if offers.is_empty():
		return
	var who_id: int = who.id
	sheet.begin_fold("Offer to teach (%d)" % offers.size(), "talk:offer_teach")
	for o in offers:
		var key: String = o[0]
		var why: String = String(o[2]) if near else "Walk over first."
		var sub := why
		var dark := String(o[3]) == "dark"
		# 0.82 (the designer: the magic half's rows too): a picture, the lesson's hours as an hourglass
		# and a number, why not inside the button; the how of it in the card a hold shows
		var hours := int(ceil(Tutor.lesson_hours(world, defs, who, key)))   # (0.91: magic's too: taught to the end now)   # 0.86: the lesson's own hours, as the timer and the sim (Tutor.lesson_hours)
		var chips := [{"id": "time", "text": "%dh" % hours, "tone": ""}] if hours > 0 else []
		if dark:
			chips.append({"id": "esteem", "text": "−%d" % int(Tutor.DARK_SPURN), "tone": "bad"})
		if sub == "":
			match String(o[3]):
				"spell":
					sub = "A lesson of %d hours beside you; the spell's lasting price is theirs." % hours
				"magic":
					sub = "Lessons beside you until magic is theirs, about %d hours." % hours
				"plan":
					sub = "A lesson of %d hours beside you." % hours
				"improve":   # 0.86
					sub = "A lesson of %d hours beside you, raising their skill toward yours." % hours
				"dark":
					sub = "%s may refuse: then they will think far less of you (%d) and not forget you asked." % [who.name, -int(Tutor.DARK_SPURN)]
				_:
					sub = "A lesson of %d hours beside you." % hours
		var icon: Texture2D = _offer_icon(key)
		if icon == null and (key.begins_with("skill:") or key.begins_with(Tutor.IMPROVE)):   # (0.86: an improving lesson too)
			icon = Pictures.skill(defs, key.get_slice(":", 1))
		var act := func():
			var agreed: bool = _command({"type": "offer_teach", "of": who_id, "what": key}) \
					and not world.events.is_empty() and world.events[-1].kind == "reply" and world.events[-1].data.get("kind", "") == "agreed"
			if agreed:
				sheet.close()
				_begin()
			elif world.entities.has(who_id):
				_open_talk(world.entities[who_id])
		if dark:   # a second tap: refused, it costs dearly
			sheet.next_icon = icon
			sheet.sure_action(String(o[1]), sub, why == "", act)
		else:
			var spec := {"icon": icon, "words": String(o[1]), "chips": chips, "enabled": why == "", "sub": sub, "title": String(o[1]), "act": act}
			if why != "":
				spec["why"] = Sheet.short_why(why)
			else:
				spec["note"] = ""   # (the how of a lesson is the held card's)
			sheet.compact(spec)
	sheet.end_fold()


## The picture on an offer's row: the spell, the building, the thing a recipe makes (none for a skill).
func _offer_icon(key: String) -> Texture2D:
	var rest := key.substr(key.find(":") + 1)
	if key.begins_with("spell:"):
		return Pictures.of(defs, key)
	if key.begins_with("plan:"):
		var Kn = Lazy.l("res://sim/systems/knowledge.gd")
		if rest.begins_with(Kn.STRUCTURE):
			return Pictures.of(defs, "structure:" + Kn.id_of(rest))
		var outs: Array = defs.get_def("processes", Kn.id_of(rest)).get("outputs", [])
		return UI.icon(defs, String(outs[0].item)) if not outs.is_empty() else null
	return null


## Why the player can't go for someone now ("" if they can): asleep, or not within a fight's reach.
func _attack_refusal(who) -> String:
	var pc := world.pc_entity()
	if Rouse.asleep(pc):
		return "%s is asleep." % pc.name
	if who.pos == null or who.tier != 1 or pc.pos == null or Combat.dist(who.pos, pc.pos) > Combat.NEAR:
		return "Too far away to go for them."
	return ""


## 0.50.3: the second tap before attacking someone (as Steal's): "Leave it" first, then what it
## costs: the one attacked, their household, whoever sees it (Combat.assault_costs, the sim's own
## numbers), the friends who may come to their side, and kin's grudges if they die.
func _open_assault(who_id: int) -> void:
	var who = world.entities.get(who_id)
	var pc := world.pc_entity()
	if who == null or not who.alive:
		sheet.close()
		return
	sheet.open("Attack %s?" % who.name)
	var cost: Dictionary = Combat.assault_costs(world, defs, pc, who)
	if not bool(cost.unprovoked):
		sheet.note("%s is already set against you: nobody will hold this fight against you." % who.name, Palette.TEXT, Pictures.figure(world, defs, who))
	else:
		sheet.note("%s hasn't raised a hand to you. They will think far less of you for it, and a friendship with them may not survive it." % who.name, Palette.TEXT, Pictures.figure(world, defs, who))
		var kin: Array = cost.household
		if not kin.is_empty():
			sheet.note("Their household will hear of it and think less of you too: %s." % Work.list_words(kin.map(func(m): return m.name)), Palette.HEARTH)
		var seen: Array = cost.witnesses
		if not seen.is_empty():
			sheet.note("%s %s close enough to see it: they'll think less of you, and word gets round." % [
					Work.list_words(seen.map(func(m): return m.name)), "is" if seen.size() == 1 else "are"], Palette.DANGER)
		else:
			sheet.note("Nobody else is close enough to see it, but %s will say who did it." % who.name, Palette.MUTED)
		var allies: Array = cost.allies
		if not allies.is_empty():
			sheet.note("%s may come to their side." % Work.list_words(allies.map(func(m): return m.name)), Palette.DANGER)
		sheet.note("If %s dies of it, their kin will hold it against you." % who.name, Palette.MUTED)
	sheet.nav("Leave it", "Talk to them instead.", true, func():
		var w2 = world.entities.get(who_id)
		if w2 != null:
			_open_talk(w2)
		else:
			sheet.close())
	var deed := sheet.sure_action("Attack %s" % who.name, "With %s, Aggressive." % _cap(_stance_label("methods", String(pc.stance.get("method", "melee")))), true, func():   # 0.69.1: and a second tap
		sheet.close()
		_attack(who_id, false))
	Sheet.tint(deed, Palette.DANGER)
	sheet.fit()


## The Trade sheet (slice 5, design 4.4): what you offer from the pack against what they
## have (their pack, and the home store when they're at home), each line with what the
## thing is worth *to them* now, and their verdict on the table as it stands. Offer sends
## the `trade` command; a refusal leaves the sheet open with their words.
func _open_trade(who) -> void:
	if _sleeping or not world.pc_entity().alive:
		return
	_stop_time()
	var pc := world.pc_entity()
	Trade.memo = {}   # 0.71: the household's stock and wants read once for the whole sheet (Pricing, a lot a row)
	if int(_trade.get("of", -1)) != who.id:
		_trade = {"of": who.id, "give": {}, "take": {}}
	var give: Dictionary = _trade.give
	var take: Dictionary = _trade.take
	var who_id: int = who.id
	for item in give.keys():  # the table can be older than the pack: never offer what's gone
		_count(give, item, mini(0, Trade.count_to_give(world, defs, pc, item) - int(give[item])))   # (0.50.3: or an animal gone out of sight)
	for item in take.keys():
		_count(take, item, mini(0, Trade.count_on_offer(world, defs, who, item) - int(take[item])))
	sheet.open("Trade with %s" % who.name)
	sheet.keep_greyed = true   # 0.91: the Offer stays pinned over the lists, greyed till something is on the table
	var why := Trade.refusal(world, defs, pc, who)
	if why == "" and (who.pos == null or (who.pos - pc.pos).length() > 1.5):
		why = "Walk over first."
	sheet.pin(true)
	_trade_pins(who, why)
	sheet.pin(false)
	sheet.heading("You offer · worth to %s" % who.name)
	var my_animals := Trade.animals_on_hand(world, defs, pc)   # 0.50.3: your household's animals in sight
	if pc.inventory.is_empty() and my_animals.is_empty():
		sheet.note("Nothing to offer.")
	for line in my_animals:
		var akey: String = line.item
		var ahave: int = line.qty
		var an: int = int(give.get(akey, 0))
		sheet.next_icon = Pictures.of(defs, akey)
		var anu: Dictionary = Pricing.next_unit(world, defs, who, akey, an, true, [])   # 0.71
		sheet.counter("%s ×%d (yours, in sight) · %s each%s" % [_cap(Trade.key_words(defs, akey)), ahave, _num(float(anu.worth)), (" · " + String(anu.words)) if String(anu.words) != "" else ""],
				an > 0, an < ahave,
				func():
					_count(give, akey, -1)
					_open_trade(who),
				func():
					_count(give, akey, 1)
					_open_trade(who),
				Palette.GOOD if an > 0 else Palette.TEXT, an, _trade_all(who, give, akey, 0), _trade_all(who, give, akey, ahave))
	# 0.84 (folk): what you wear or hold folded below the rest, as on the give sheet (open while any of
	# it is on the table, so what is offered is always in sight)
	var t_spare := []
	var t_on := []
	for st in _sorted_stacks(pc.inventory):
		(t_on if _worn_or_held(pc, String(st.item), Inventory.grade(st)) else t_spare).append(st)
	var t_open := t_on.any(func(st): return int(give.get(Inventory.stack_key(st), 0)) > 0)
	for st in t_spare + t_on:
		if not t_on.is_empty() and st == t_on[0]:
			sheet.begin_fold("What you're wearing or holding (%d)" % t_on.size(), "trade:worn", t_open)
		var item: String = Inventory.stack_key(st)  # 0.30: the table is keyed by item and grade ("spear+2"); 0.64: and an enchantment; 0.68: and a plan's key
		var have: int = st.qty
		var n: int = int(give.get(item, 0))
		var label: String = _cap(Trade.key_words(defs, item))
		# 0.58 (playtest: "I need an indicator of what I'm wearing when I'm giving stuff to people"):
		# what's worn or in hand is marked, and offering the one you wear says so
		var mark := _held_mark(pc, String(st.item), Inventory.grade(st))
		sheet.next_icon = _stack_icon(st)
		# 0.87 (playtest: "Trade screen with Bree in hearthfold is super laggy"): a tap puts this row and
		# the pinned rows right (`_trade_tap`), not the whole sheet: 114 of Bree's rows were built again a tap
		var fresh := _fresh_word(st)
		var pouch := _pouch_words(pc, String(st.item))
		var line_of := func() -> Array:
			var k: int = int(give.get(item, 0))
			var bare := _gives_last_worn(pc, String(st.item), Inventory.grade(st), k)
			var nu: Dictionary = Pricing.next_unit(world, defs, who, item, k, true, [pc.inventory])   # 0.71: the next one's worth to them, as the table stands, and why
			return ["%s ×%d%s%s%s · %s each%s%s" % [label, have, fresh, mark, pouch, _num(float(nu.worth)), (" · " + String(nu.words)) if String(nu.words) != "" and String(nu.why) != "turn" else "", (" · " + bare) if bare != "" else ""],
					k > 0, k < have, Palette.DANGER if bare != "" else (Palette.GOOD if k > 0 else Palette.TEXT), k]
		var ln: Array = line_of.call()
		var ref := {}
		ref["h"] = sheet.counter(ln[0], ln[1], ln[2],
				func():
					_count(give, item, -1)
					_trade_tap(who, ref.h, line_of),
				func():
					_count(give, item, 1)
					_trade_tap(who, ref.h, line_of),
				ln[3], ln[4], _trade_all(who, give, item, 0), _trade_all(who, give, item, have))
	if not t_on.is_empty():
		sheet.end_fold()
	sheet.heading("You ask · %s has%s" % [who.name, " (pack and store)" if Trade.at_home(world, who) else ""])
	var theirs := Trade.on_offer(world, defs, who)
	var their_src := Trade.sources(world, defs, who)   # (0.87: once for the list, not once a row)
	if theirs.is_empty():
		sheet.note("Nothing to trade.")
	for line in theirs:
		var item: String = line.item
		var have: int = line.qty
		var n: int = int(take.get(item, 0))
		var label: String = _cap(Trade.key_words(defs, item))
		sheet.next_icon = Pictures.of(defs, item) if Trade.is_animal(item) else (_plan_icon(Inventory.key_plan(item)) if item.contains("#") else UI.icon(defs, Inventory.key_item(item)))   # 0.50.3: an animal they'd sell (0.68: a plan by what it teaches)
		var fresh := _fresh_key_word(their_src, item)
		var line_of := func() -> Array:
			var k: int = int(take.get(item, 0))
			var tu: Dictionary = Pricing.next_unit(world, defs, who, item, k, false, Trade.sources(world, defs, who))   # 0.71: the next one they'd part with, and why
			return ["%s ×%d%s · %s each%s" % [label, have, fresh, _num(float(tu.worth)), (" · " + String(tu.words)) if String(tu.words) != "" and String(tu.why) != "turn" else ""],
					k > 0, k < have, Palette.GOOD if k > 0 else Palette.TEXT, k]
		var ln: Array = line_of.call()
		var ref := {}
		ref["h"] = sheet.counter(ln[0], ln[1], ln[2],
				func():
					_count(take, item, -1)
					_trade_tap(who, ref.h, line_of),
				func():
					_count(take, item, 1)
					_trade_tap(who, ref.h, line_of),
				ln[3], ln[4], _trade_all(who, take, item, 0), _trade_all(who, take, item, have))
	sheet.fit(0.42)   # 0.62: less of the screen for the lists, now that the verdict and the table stand above them
	Trade.memo = null


## 0.87: the Trade sheet's pinned rows (what came of the last offer or the verdict, the table, Offer
## and each side's load), drawn on opening and again on each tap (Sheet.repin) without the lists.
func _trade_pins(who, why: String) -> void:
	var pc := world.pc_entity()
	var give: Dictionary = _trade.give
	var take: Dictionary = _trade.take
	var who_id: int = who.id
	var ap := Trade.appraise(world, defs, pc, who, give, take)
	var tone: Color = Palette.TEXT
	match ap.verdict:
		"more":
			tone = Palette.HEARTH
		"pleased", "gift":
			tone = Palette.GOOD
	# 0.62 (playtest: "pin the 'offer X, ask Y, Z would be pleased/wants more' to the top of the
	# sheet so when I scroll down I can still see it"): what came of the last offer, the verdict,
	# the table and Offer stay above the lists while they scroll (Sheet.pin), and nothing above
	# the rows changes as things go on the table (the bounce: the table appearing over them).
	# The pinned rows keep one height (the verdict two lines, the table one strip of pictures, Offer
	# and its worth): on a phone the list reaches the top bar, so a pinned row growing would take
	# the room from the list's top, under the thumb.
	var said_now: bool = String(_trade.get("said", "")) != "" and String(_trade.get("said_for", "")) == str(give) + str(take)   # what came of the last offer, until the table changes
	if why != "":
		sheet.note(why, Palette.DANGER.lightened(0.2), null, 2)
	elif said_now:
		sheet.note(String(_trade.said), Palette.DANGER, null, 2)
	else:
		sheet.note(ap.words, tone, null, 2)
	var on_table: bool = not (give.is_empty() and take.is_empty())
	var gave := []   # 0.39: the table at a glance, as icons with how many
	var asked := []
	for k in give:
		gave.append(_trade_thing(k, int(give[k])))
	for k in take:
		asked.append(_trade_thing(k, int(take[k])))
	sheet.icon_strip([{"word": "You give", "things": gave}, {"word": "For", "things": asked}])
	# 0.71 (playtest: pricing by need): the table's strongest reason in a few words ("turnips: they have plenty")
	sheet.action("Offer", ("Worth to %s: you give %s, you ask %s.%s" % [who.name, _num(ap.give), _num(ap.take), (" " + _cap(String(ap.why)) + ".") if String(ap.why) != "" else ""]) if on_table else "Put something on the table: tap + on a row, or hold it for all.", why == "" and on_table, func():
		# 0.25 (playtest: the refusal "was obscured by the trade screen"): why not is said on
		# the sheet itself, in red at its top, not in a message underneath it.
		var err := _apply({"type": "trade", "of": who_id, "give": give.duplicate(), "take": take.duplicate()})
		if err == "":
			dirty = true
			if not world.events.is_empty() and world.events[-1].kind == "reply" and world.events[-1].data.get("kind", "") == "agreed":
				_trade = {}
				sheet.close()
				return
			_trade["said"] = String(world.events[-1].data.get("text", "")) if not world.events.is_empty() and world.events[-1].kind == "reply" else ""
		else:
			_trade["said"] = err
		_trade["said_for"] = str(give) + str(take)
		_open_trade(who))
	# 0.69.1 (playtest: "pin the inventory weight outcomes alongside the offer/acceptance/value, so
	# it's visible when either party would end up overweight"): each side's load as the table stands,
	# pinned with the verdict and Offer: a sack, kg after / what they can carry, red past it.
	sheet.chip_line(_trade_load_chips(pc, who, give, take))


## 0.69.1: the Trade sheet's loads: you and them, each a sack, kg after the table / what they can
## carry (Trade.loads_after), red (and "!") when the trade would leave them over it.
func _trade_load_chips(pc, who, give: Dictionary, take: Dictionary) -> Array:
	var la: Dictionary = Trade.loads_after(world, defs, pc, who, give, take)
	var out := []
	for side in [["you", "You"], ["them", String(who.name)]]:
		var kg: float = float(la[side[0]][0])
		var most: float = float(la[side[0]][1])
		var over: bool = kg > most + 1e-6
		out.append({"id": "load", "text": "%s %d/%d%s" % [side[1], roundi(kg), roundi(most), "!" if over else ""], "tone": "bad" if over else ""})
	return out


## 0.62 (playtest: "Holding down the button next to items in trade should offer/ask all of them"):
## a held − or + sets that line of the table to `to` (none, or all there is) and redraws.
## 0.87: a tap on a Trade row's − or +: the table changed by one, so that row and the pinned rows
## (verdict, table, Offer, loads) are put right; the rest of the list stands (a row's worth reads
## only its own count). The long press (`_trade_all`) and Offer still draw the whole sheet.
func _trade_tap(who, h, line_of: Callable) -> void:
	if not sheet.visible or h == null or not is_instance_valid(h):
		_open_trade(who)
		return
	var pc := world.pc_entity()
	Trade.memo = {}
	var ln: Array = line_of.call()
	sheet.set_counter(h, ln[0], ln[1], ln[2], ln[3], ln[4])
	var why := Trade.refusal(world, defs, pc, who)
	if why == "" and (who.pos == null or (who.pos - pc.pos).length() > 1.5):
		why = "Walk over first."
	sheet.repin(func(): _trade_pins(who, why))
	Trade.memo = null


func _trade_all(who, table: Dictionary, key: String, to: int) -> Callable:
	return func():
		_count(table, key, to - int(table.get(key, 0)))
		_open_trade(who)


## 0.50.3: a table line as an icon: an item (with its grade), or one of a kind of animal.
func _trade_thing(k: String, n: int) -> Dictionary:
	if Trade.is_animal(k):
		var kind := Trade.animal_kind(k)
		return {"tex": Pictures.of(defs, k), "count": n, "badge": "×%d" % n, "abbr": kind.left(5),
				"title": _cap(Trade.key_words(defs, k)) + ((" ×%d" % n) if n > 1 else ""),
				"body": "Led home on a rope: it follows whoever takes it to their pen. Worth most to a household that has few."}
	return _item_thing(Inventory.key_item(k), Inventory.key_grade(k), n, "×%d" % n)


## Adds to (or takes from) a trade line; a line at 0 is dropped.
static func _count(table: Dictionary, item: String, by: int) -> void:
	var n: int = int(table.get(item, 0)) + by
	if n <= 0:
		table.erase(item)
	else:
		table[item] = n


## A person's life story and recent events (M6), from the talk sheet or the menu.
func _open_story(id: int) -> void:
	_stop_time()
	HistoryScreens.person(sheet, world, defs, id, func(): _open_family(id))


# --- 0.45: graves and families ------------------------------------------------------------------

## The rows to lay a body to rest (under each kind of grave, with what it takes), or why not.
func _lay_rows(body) -> void:
	var pc := world.pc_entity()
	if body.pos == null:
		return
	var body_id: int = body.id
	var begun = Graves.plan_for(world, body.id)
	sheet.heading("Lay %s to rest" % body.name)
	if begun != null:
		var bd: Dictionary = defs.get_def("structures", begun.type)
		var why_b: String = Graves.lay_refusal(world, defs, pc, body, String(begun.type))
		sheet.next_icon = Pictures.of(defs, "structure:" + String(begun.type))
		sheet.action("Carry on with the %s" % String(bd.label).to_lower(), why_b if why_b != "" else "%s of work left." % _duration(int(Building.hours_left(defs, begun) * 60)), why_b == "", func():
			_lay(body_id, String(begun.type)))
		if not Graves._beside_body(begun, body):   # 0.83.3 (playtest: "I should be able to bury where they lay"): the grave begun elsewhere, raised here instead
			var why_h: String = Graves.lay_refusal(world, defs, pc, body, String(begun.type), true)
			sheet.next_icon = Pictures.of(defs, "structure:" + String(begun.type))
			sheet.action("Raise it here, where they lie", why_h if why_h != "" else "The %s begun elsewhere comes here, with its stone and work." % String(bd.label).to_lower(), why_h == "", func():
				_lay(body_id, String(begun.type), true))
	for kind in (Graves.markers(defs) if begun == null else []):
		var d: Dictionary = defs.get_def("structures", kind)
		var why: String = Graves.lay_refusal(world, defs, pc, body, kind)
		var mk: String = kind
		sheet.next_icon = Pictures.of(defs, "structure:" + kind)
		var takes: String = (_cap(Building.materials_words(defs, _inputs(d))) + ", with ") if not _inputs(d).is_empty() else ""
		sheet.action("Raise a %s" % String(d.label).to_lower(), why if why != "" else "%s%s of work, in the burial ground. %s's name goes on it, and the body goes; tap it to read their story." % [
				takes, _duration(int(float(d.build.labour_hours) * 60)), body.name], why == "", func(): _lay(body_id, mk))
	if begun == null and not Graves.markers(defs).is_empty():   # 0.83.3: a grave right where they lie, not in the burial ground
		var hk: String = Graves.markers(defs)[-1]
		for kind in Graves.markers(defs):
			if Graves.lay_refusal(world, defs, pc, body, kind, true) == "":
				hk = kind
				break
		var why_n: String = Graves.lay_refusal(world, defs, pc, body, hk, true)
		sheet.next_icon = Pictures.of(defs, "structure:" + hk)
		sheet.action("Raise a %s here, where they lie" % String(defs.get_def("structures", hk).label).to_lower(), why_n if why_n != "" else "Beside the body, out of the burial ground.", why_n == "", func():
			_lay(body_id, hk, true))
	# 0.69.1 (playtest: "bury without a headstone, like an animal: for bandits, hiding bodies"): beside the rows above
	if defs.has("processes", Graves.PLAIN_PROCESS):
		var pd: Dictionary = defs.get_def("processes", Graves.PLAIN_PROCESS)
		var pwhy: String = Work.check(world, defs, pc, Graves.PLAIN_PROCESS).why
		if pwhy == "" and not Graves.plain_bodies(world, pc).has(body):
			pwhy = "Walk over to %s first." % body.name
		sheet.next_icon = Pictures.figure(world, defs, body)
		sheet.action(String(pd.label), pwhy if pwhy != "" else "%s · no marker" % _duration(int(pd.labour_minutes)), pwhy == "", func():
			if _command({"type": "work", "process": Graves.PLAIN_PROCESS, "repeat": false, "target": body_id}):
				sheet.close()
				_begin())


func _lay(body_id: int, kind: String, here := false) -> void:
	var n_before := world.plans.size()
	if not _command({"type": "lay_to_rest", "body": body_id, "marker": kind, "here": here}):
		return
	sheet.close()
	var pc := world.pc_entity()
	if pc.action != null and pc.action.type == "build":
		_begin()
	elif world.plans.size() > n_before:
		hud.toast("Laid in the burial ground: walk there and Do → Work on it, or your household will see to it.", Palette.TEXT, 7.0)


## A grave: who lies there, as tapping their body told it, their story and family; pick it up.
func _open_grave(s: Dictionary) -> void:
	if _sleeping:
		return
	_stop_time()
	var d: Dictionary = defs.get_def("structures", s.type)
	var who = Graves.buried_in(world, s)
	sheet.open(String(d.label) if who == null else "%s · %s" % [d.label, who.name])
	if who == null:
		sheet.note("No name is cut on it.", Palette.TEXT, Pictures.of(defs, "structure:" + String(s.type)))
	else:
		var cal: Dictionary = defs.config.calendar
		var age: int = (int(who.died) - int(who.born)) / Clock.year_seconds(cal)
		var ob: Dictionary = EventText.obituary_of(world, int(who.id))
		var how: String = EventText.end_words(defs, ob) if not ob.is_empty() else "died of %s" % EventText.died_of(defs, who.cause)
		sheet.note("Here lies %s, %d years. %s, %s." % [who.name, age, _cap(how), Clock.describe(int(who.died), cal)], Palette.TEXT, Pictures.of(defs, "structure:" + String(s.type)))
		var line := LifeStory.resting_words(world, defs, who.id)
		if line != "":
			sheet.note(line)
		var wid: int = who.id
		sheet.nav("Their story", "What they did and went through.", true, func(): _open_story(wid))
		sheet.nav("Their family", "Parents, grandparents, brothers and sisters, partners, children.", true, func(): _open_family(wid))
	var pc := world.pc_entity()
	if pc.alive:
		var why: String = Graves.pick_up_refusal(world, defs, pc, s)
		var sid: int = s.id
		sheet.action("Pick it up", why if why != "" else "Carry it and set it down somewhere else (Do → Set it down, where you stand).", why == "", func():
			if _command({"type": "pick_up", "structure": sid}):
				hud.toast("You carry the %s. Do → Set it down where it should stand." % String(d.label).to_lower(), Palette.TEXT, 6.0)
				sheet.close())
		_upgrade_rows(s, func(): _open_grave(s))   # 0.46: a marker raised to a headstone
	sheet.fit()


## 0.96 (the designer: "allow the leader to pick up and move the burial ground by moving the center
## tile"): a burial ground's marker: whose ground it is, the graves in it and the room left, and for
## the village's head "Move the burial ground" (the two-tap ghost of the whole block, `_ground_tapped`;
## the sim's `move_graves` says why not). Anyone else sees why they can't, in the red fold.
func _open_ground_marker(s: Dictionary) -> void:
	if _sleeping:
		return
	_stop_time()
	var pid: String = Graves.place_of_marker(defs, s)
	var name: String = Places.label(world, pid) if pid != "" else "a village"
	sheet.open("Burial ground · %s" % name)
	map_view.show_ground(pid)   # 0.97: the ground kept for the dead drawn only while its marker is tapped
	var n: Array = Graves.ground_counts(world, defs, pid)
	sheet.note("%s dead are laid here, in rows. Nothing else may be built on the ground or against it." % ((name + "'") if name.ends_with("s") else (name + "'s")),
			Palette.TEXT, Pictures.of(defs, "structure:" + String(s.type)))
	sheet.chips([{"text": "%d grave%s" % [int(n[0]), "" if int(n[0]) == 1 else "s"]},
			{"text": "%d free" % int(n[1]), "colour": Palette.WHY if int(n[1]) == 0 else Palette.TEXT,
				"body": "When this ground is full, the village chooses more ground beside it, and the marker goes there." if int(n[1]) == 0 else ""}])
	var pc := world.pc_entity()
	var mv = Graves.move_plan_of(world, pid)   # 0.97: a move planned: its work left, and calling it off
	if mv != null:
		sheet.note("A move is planned: %s of work left. The village works on it as on any plan, and you can too (Do, beside the new marker). The graves go when it's done." % _duration(int(Building.hours_left(defs, mv) * 60)),
				Palette.TEXT, Pictures.of(defs, "structure:" + String(s.type)))
	if pc.alive and mv != null:
		var cwhy: String = Graves.call_off_refusal(world, defs, pc, pid)
		var c_pid := pid
		sheet.action("Call off the move", cwhy if cwhy != "" else "The plan goes, and the work done on it with it.", cwhy == "", func():
			if _command({"type": "call_off_graves", "place": c_pid}):
				hud.toast("The move of the burial ground is called off.", Palette.TEXT, 5.0)
			sheet.close(),
			"", Pictures.of(defs, "structure:" + String(s.type)))
	if pc.alive:
		var why: String = Graves.head_refusal(world, defs, pc, pid)
		if why == "" and mv != null:
			why = "A move is planned already: call it off first."
		var at_pid := pid
		var hrs: int = Graves.move_hours(world, defs, pid) if why == "" else 0
		sheet.action("Move the burial ground", why if why != "" else "Tap where its marker should stand: the whole ground shows, every grave of it. Tap there again to plan the move: about %d hours of work, the graves and the dead under them going when it's done." % hrs, why == "", func():
			sheet.close()
			_stop_placing()
			_moving_ground = at_pid
			map_view.show_ground(at_pid)   # 0.97: shown while the move is placed
			hud.toast("Tap where the burial ground's marker should stand: the whole ground shows. Open any menu to cancel.", Palette.TEXT, 8.0, PLACING_TOAST),
			"The ground must be open grass or woods with a tile clear round it, %d tiles from any building, %d from the village, and within %d tiles of it." % [Graves.CLEAR, Graves.MARGIN, Graves.REACH],
			Pictures.of(defs, "structure:" + String(s.type)))
	sheet.fit()


## 0.97 (the designer: "Only show the grey reserved-tiles highlight when the player taps the marker
## headstone"): a sheet opened or closed hides the ground drawn, unless a move of it is being placed.
func _hide_ground() -> void:
	if _moving_ground == "" and map_view != null:
		map_view.show_ground("")


## 0.96: a tap while a burial ground is being moved: the first shows the whole ground there (green
## if it can go, red and why if not); a tap on the shown ground moves it there.
func _ground_tapped(tile: Vector2i) -> void:
	var pid := _moving_ground
	var pe = world.entities.get(int(world.place_ids.get(pid, -1)))
	if pe == null or not pe.ai.has("graves_rows"):
		_stop_placing()
		return
	var on_it: bool = _place_at.x >= 0 and Graves.move_block(world, defs, pid, _place_at).has_point(tile)
	if not on_it:
		_place_at = tile
		var problem: String = Graves.site_refusal(world, defs, pid, tile)
		map_view.set_ghost(Graves.MARKER, tile, problem == "", Graves.move_block(world, defs, pid, tile).grow(1))   # (0.97: every block, as one)
		hud.untoast(PLACING_TOAST)
		hud.toast("Tap it again to plan the move here, or tap elsewhere. Open any menu to cancel." if problem == "" else (problem + " Tap somewhere else."), Palette.TEXT, 30.0, PLACING_TOAST)
		return
	var at := _place_at
	_stop_placing()
	if _command({"type": "move_graves", "place": pid, "x": at.x, "y": at.y}):
		var mvp = Graves.move_plan_of(world, pid)
		hud.toast("The move is planned: %s of work. The village works on it, and so can you (Do, beside the new marker); the graves go when it's done." % _duration(int(Building.hours_left(defs, mvp) * 60) if mvp != null else 60), Palette.GOOD, 7.0)


## 0.45 (playtest: "family trees... So I can see who people's grandparents and stuff are"): one
## person's kin, each name a tap to their story; the dead marked.
func _open_family(id: int) -> void:
	_stop_time()
	var e = world.entities.get(id)
	sheet.open("%s's family" % (e.name if e != null else "Someone"))
	var groups := [["Grandparents", Kin.grandparents(world, id)], ["Parents", Kin.parents(world, id)],
			["Brothers and sisters", Kin.siblings(world, id)], ["Partners", Kin.partners(world, id)],
			["Children", Kin.children(world, id)], ["Grandchildren", Kin.grandchildren(world, id)]]
	var any := false
	for g in groups:
		any = any or not g[1].is_empty()
	if any and e != null:   # 1.1 (family_tree): the tree first (view/family_tree.gd), the list folded under it
		var tree := FamilyTree.new()
		tree.setup(_family_gens(e, groups), func(rid): _open_story(rid))
		sheet.add(tree)
		sheet.begin_fold("Everyone, with ages and homes", "family_list")
	for g in groups:
		if g[1].is_empty():
			continue
		sheet.heading(g[0])
		for r in g[1]:
			_kin_row(r)
	if any and e != null:
		sheet.end_fold()
	if not any:
		sheet.note(("No kin that anyone here knows of: %s came alone, and has no partner or children yet." % e.name) if e != null else "No kin that anyone here knows of: they came alone, and have no partner or children yet.", Palette.TEXT)   # 0.91: never "they has"
	sheet.fit(HistoryScreens.TALL)


## 1.1: the family tree's rows (FamilyTree.setup): grandparents, parents, then brothers and sisters,
## the person, and partners on one row, children, grandchildren; each card's name in its map colour
## and a short line under it ("aged 34", "died at 54", "growing up", "away").
func _family_gens(e, groups: Array) -> Array:
	var me := {"id": int(e.id), "name": String(e.name), "me": true, "dead": not e.alive, "sub": "", "colour": _tree_colour(e)}
	me["sub"] = _tree_sub(me)
	var row0 := []
	for r in groups[2][1]:
		row0.append(_tree_card(r, {"sibling": true}))
	row0.append(me)
	for past in [false, true]:   # (those standing beside the person, then those of before)
		for r in groups[3][1]:
			if bool(r.get("past", false)) == past:
				row0.append(_tree_card(r, {"partner": true, "past": past}))
	var out := []
	for g in [[-2, groups[0][1]], [-1, groups[1][1]], [0, null], [1, groups[4][1]], [2, groups[5][1]]]:
		if g[1] == null:
			out.append([0, row0])
		elif not (g[1] as Array).is_empty():
			out.append([g[0], (g[1] as Array).map(func(r): return _tree_card(r, {}))])
	return out


func _tree_card(r: Dictionary, extra: Dictionary) -> Dictionary:
	var k = world.entities.get(int(r.id)) if not r.get("pending", false) and int(r.get("id", -1)) >= 0 else null
	var c := {"id": int(r.id) if k != null else -1, "name": String(r.name), "dead": bool(r.get("dead", false)), "pending": bool(r.get("pending", false)),
			"colour": _tree_colour(k) if k != null else Palette.ON_MAP}
	c.merge(extra)
	c["sub"] = _tree_sub(c)
	return c


## 1.2 (family_tree_colours; the designer: "In the family tree, the current character's name in green and
## past characters' names in gold"): the character you play green (Palette.ON_MAP_PC, whatever the
## setting), one you once were gold (`world.lineage`), anyone else their map colour.
func _tree_colour(k) -> Color:
	if int(k.id) == int(world.pc):
		return Palette.ON_MAP_PC
	for l in world.lineage:
		if int(l.get("id", -1)) == int(k.id):
			return Palette.ON_MAP_PAST
	return map_view.name_colour(k)


func _tree_sub(c: Dictionary) -> String:
	if c.get("pending", false):
		return "growing up"
	var k = world.entities.get(int(c.get("id", -1)))
	if k == null:
		return "long gone"
	var cal: Dictionary = defs.config.calendar
	if Settling.abroad(k):
		return "away"
	var age: int = ((int(k.died) if not k.alive else world.time) - int(k.born)) / Clock.year_seconds(cal)
	return ("died at %d" % age) if not k.alive else ("aged %d" % age)


func _kin_row(r: Dictionary) -> void:
	var cal: Dictionary = defs.config.calendar
	var bits := PackedStringArray()
	if r.get("pending", false):
		bits.append("growing up away, home at %d" % int(defs.config.chronicle.come_of_age_years))
	else:
		var k = world.entities.get(int(r.id))
		if k != null:
			var age: int = ((int(k.died) if not k.alive else world.time) - int(k.born)) / Clock.year_seconds(cal)
			if Settling.abroad(k):   # 0.56: gone home beyond the map, not dead
				bits.append("%d" % (((world.time - int(k.born)) / Clock.year_seconds(cal))))
				bits.append("away in %s" % String(k.ai.left.get("home", "far away")))
			else:
				bits.append(("died aged %d" % age) if not k.alive else ("%d" % age))
				if k.alive and Children.is_child(k):
					bits.append(Children.stage(world, defs, k))   # 0.84: a baby, a child, a youth
			if k.alive:
				var home := Places.home_id(world, k)
				if home != "":
					bits.append("of " + EventText._place(world, home))
	if r.get("half", false):
		bits.append("half-sibling")
	if r.get("past", false):
		bits.append("once")
	var words := "%s · %s" % [String(r.name), " · ".join(bits)] if not bits.is_empty() else String(r.name)
	var colour: Color = Palette.MUTED if r.get("dead", false) else Palette.TEXT
	if r.get("pending", false) or int(r.id) < 0 or not world.entities.has(int(r.id)):
		sheet.note(words, colour)
		return
	var rid: int = int(r.id)
	sheet.next_nav = true   # 0.51.1: the button opens a page
	sheet.row(words, "Story", func(): _open_story(rid), colour, Callable(), Pictures.figure(world, defs, world.entities[rid]))


## The Lead sheet (slice 6): Menu → the group the player belongs to that isn't a trip's band
## (that one is Talk → Band). Every member with what they think of its leader and how loyal that
## makes them; Leave when someone else leads it. (0.79: companies are gone, and with them
## founding one, Assign, Summon, Expel and Invite.)
func _open_lead() -> void:
	if _sleeping or not world.pc_entity().alive:
		return
	_stop_time()
	var pc := world.pc_entity()
	var g = Groups.group_of(world, pc)
	if (g == null or Trip.is_trip(g)) and (_leading_out(pc) or not Defend.aid_for(world, pc).is_empty()):   # 0.79: leading a band out: its orders; 0.80: and those sent to help
		sheet.open("Your band")
		if _leading_out(pc):
			_order_rows(_open_lead)
		for ag in Defend.aid_for(world, pc):
			_aid_rows(ag, _open_lead)
		sheet.fit()
		return
	if g == null:
		return
	if Trip.is_trip(g):
		return   # (Talk → Band)
	sheet.open(g.name)
	var chief = Groups.leader(world, g)
	var leading: bool = chief != null and chief.id == pc.id
	var people := Groups.members(world, g)
	if not leading:
		sheet.note("%s leads now. %s" % [chief.name if chief != null else "No one", _opinion_words(Social.opinion(world, chief.id, pc.id)) if chief != null else ""], Palette.HEARTH)
		sheet.action("Leave %s" % g.name, "Go your own way.", true, func():
			_command({"type": "lead", "do": "leave"})
			sheet.close())
	if leading and _leading_out(pc):   # 0.79: out with them: the band's orders first
		_order_rows(_open_lead)
	sheet.heading("Members · %d" % (people.size() - 1))
	if people.size() <= 1:
		sheet.note("No one else.")
	for m in people:
		if m == chief:
			continue
		var where := ""
		if m.pos != null and pc.pos != null:
			var d: int = Combat.dist(m.pos, pc.pos)
			where = "right here" if d <= 1 else ("%d tiles %s" % [d, _compass(m.pos - pc.pos)])
		sheet.note("%s · %s · %s%s" % [m.name, _opinion_words(Social.opinion(world, m.id, chief.id if chief != null else pc.id)).to_lower(),
				Groups.loyalty_words(world, m, chief if chief != null else pc), (" · " + where) if where != "" else ""], Palette.TEXT)
	sheet.fit(0.7)


## 0.46: the regard bar's colour: red for dislike, a warm amber to a friend's 30, green past it.
static func _regard_colour(v: float) -> Color:
	if v <= -5.0:
		return Palette.DANGER
	return Palette.GOOD if v >= Requests.FRIEND_OPINION else Palette.HEARTH


static func _opinion_words(v: float) -> String:
	if v >= 60:
		return "Thinks highly of you"
	if v >= 30:
		return "Likes you"
	if v >= 5:
		return "Friendly toward you"
	if v > -5:
		return "Neither likes nor dislikes you"
	if v > -30:
		return "Cool toward you"
	return "Dislikes you"


## 0.31+ (playtest: "better than 'going about their day' for friends... if I've only just met
## someone it just says 'going about their day' or 'resting'... and a scale in between").
## What someone lets you see of them, by what they think of you:
##  - a stranger (under 10): roughly what they're doing; what they wear, plainly
##  - an acquaintance (10+): what work, and how they are (the worst of their needs)
##  - a friend (30+): what they mean to do next, and every need that's pressing
##  - close (60+): their mood, and what they'd be glad of (and if they're too thinly dressed)
const KNOW_ACQUAINTED := 10.0
const KNOW_FRIEND := 30.0
const KNOW_CLOSE := 60.0

## 0.60 (playtest: "Asleep" beside "Next: tired: off to bed", and "Next: has something to ask"
## after the offer was taken): the goal a think left behind that is no longer what they mean to
## do. Asleep, they mean nothing next; an offer once made and answered is behind them.
func _goal_stale(e, goal: String) -> bool:
	if Rouse.asleep(e):
		return true
	if goal == "offer":
		var o = world.pc_entity().ai.get("offer")
		return not (o is Dictionary and int(o.get("from", -1)) == e.id) and Offers.candidates(world, defs, e).is_empty()   # (the list, not `candidate`: that draws on world.rng)
	return false


func _insight(e, regard: float) -> Array:
	var out := []
	# 0.50: a grudge they hold against you or yours is plain to see (sim/systems/grudges.gd)
	var held: Dictionary = Lazy.l("res://sim/systems/grudges.gd").to_settle(world, world.pc_entity(), e) if e.id != world.pc else {}
	if not held.is_empty():
		var whom = world.entities.get(int(held.b))
		var why: String = {"kin": "for the death of their kin", "band": "for one of their band", "caught": "for being caught",
				"robbed": "for what was taken", "came_back": "for what was done to them",
				"coerced": "for the tithe you forced", "refused": "for the tithe refused", "broke_word": "for a broken word",   # 0.69 (sim/systems/pacts.gd)
				"thrown_off": "for throwing off a pact", "poached": "for a pact taken from them",
				"rebel": "in the feud between your villages", "minted": "for the coin you struck"}.get(String(held.state.get("why", "")), "")   # (0.97: sim/systems/mint.gd)
		out.append(["Holds a grudge against %s%s." % ["you" if whom == world.pc_entity() else (whom.name if whom != null else "your household"), (" " + why) if why != "" else ""],
				Palette.DANGER, "A grudge"])
	if regard < KNOW_ACQUAINTED:
		var rough := "Going about their day."
		if e.action != null:
			match e.action.type:
				"sleep":
					rough = "Resting."
				"walk":
					rough = "On the move."
				"work", "build":
					rough = "Busy at something."
				"chat":
					rough = "Talking with someone."
		out.append([rough, Palette.TEXT, rough.trim_suffix(".")])   # 0.46: no "know them better" (the regard bar says how far)
		return out   # (what they wear and hold is the icon row under these lines: 0.39)
	# 0.39: each line carries a word or two for a chip on the Talk sheet ([line, colour, chip]);
	# the line itself is what a tap on the chip shows, and the People list still reads line one.
	if e.action != null or e.in_break or regard < KNOW_FRIEND:   # (a friend's feelings are told below)
		out.append([_doing_words(e), Palette.TEXT, _doing_words(e).trim_suffix(".")])
	if regard >= KNOW_FRIEND:
		var goal := String(e.ai.get("goal", ""))
		var next: String = map_view.GOAL_WORDS.get(goal, "") if not _goal_stale(e, goal) else ""
		if next != "":
			out.append(["Meaning to: %s." % next.to_lower(), Palette.TEXT, "Next: %s" % next.to_lower()])
		var pressing := PackedStringArray()
		for id in defs.ids("needs"):
			var st := Needs.stage_of(defs, e, id)
			if not st.is_empty():
				pressing.append(_stage_said(e, id, String(st.get("label", st.id)).to_lower()))   # 0.91: "wanting a bed of their own"
		if pressing.is_empty():
			out.append(["Nothing much troubling them.", Palette.TEXT, "Untroubled"])
		for w in pressing:
			out.append([("%s." % _cap(w)) if w.begins_with("wanting ") else "Feeling %s." % w, Palette.HEARTH, w])
	if regard >= KNOW_FRIEND:   # 0.54: whether they share their village's ways (systems/bent.gd)
		var fw: String = Bent.fit_words(world, defs, e)
		if fw != "":
			out.append([fw, Palette.GOOD if Bent.fit_home(e) > 0.0 else Palette.HEARTH, "Shares its ways" if Bent.fit_home(e) > 0.0 else "At odds with its ways"])
		# 0.88 (playtest: "when you're friends with someone it should tell you in their sheet whether or
		# not they worship a god, and if so which one"): 0.91: the Talk sheet's "Worships" row says it
		# (`_worships_row`), with the god's picture
	if regard >= KNOW_CLOSE:
		out.append(["In %s spirits (mood %d)." % [_mood_word(Needs.mood(defs, e)).to_lower(), roundi(Needs.mood(defs, e))], Palette.TEXT,
				"Mood %d · %s" % [roundi(Needs.mood(defs, e)), _mood_word(Needs.mood(defs, e)).to_lower()]])
		var glad := PackedStringArray()
		for f in Kindness.favours(world, defs, world.pc_entity(), e):
			var fid := String(f.id)
			var word := "something to eat" if fid == "food" else ("something to drink" if fid == "water" else ("firewood" if fid == "fuel" else ("materials for their building" if fid.begins_with("plan:") else ("what their work needs" if fid.begins_with("work:") else String(f.label).to_lower()))))
			if not word in glad:
				glad.append(word)
		if Needs.carried_property(defs, e, "insulation") < float(defs.config.person.get("winter_insulation", 10.0)):
			glad.append("warmer clothes")
		for g in glad.slice(0, 4):
			out.append(["They'd be glad of %s." % g, Palette.GOOD, "Glad of %s" % g])
	return out


func _doing_words(e) -> String:
	if e.in_break:
		return "Not themselves: %s." % e.break_state.get("why", "")
	if Combat.in_combat(world, e):
		return "In a fight."
	if e.action != null:
		match e.action.type:
			"sleep":
				return "Asleep."
			"walk":
				return "On the move."
			"work":
				return "%s." % defs.get_def("processes", e.action.process).label
			"build":
				return "Building."
			"chat":
				return "Talking with %s." % world.entities[int(e.action.with)].name
			"teach":
				return "Teaching."
	var w := Needs.worst(defs, e)
	return "%s." % String(w[1].get("label", "")).capitalize() if not w.is_empty() else "Going about their day."


## 0.62.1 (playtest: "4 taps on 'Stone' dropped stone, the fine longbow and 2 turnips"): the
## Pack sheet redrawn by a tap on one of its rows (`again`) keeps every row where it was: the
## rows the opening showed stay, a thing all dropped or taken is a greyed "· none left" row
## (`_pack_seen`), a pile appearing underfoot keeps the rows' Drop (a drop onto it is a drop)
## and its tabs go above the list (pinned: the panel grows up, the list stays), the order
## never changes (`_sorted_stacks` breaks ties), and a pile emptied by Take stays its sheet.
var _pack_seen := {}   # "pack" / "store" -> {"item|q": true}: the rows this opening has shown
var _pack_kind := ""   # the store's label the sheet last showed ("pile")


## 0.77: the store at hand: aboard, the boat's hold (none in a raft or a coracle), else the store beside you.
func _store_here(pc):
	return Rafts.hold(world, pc) if Rafts.aboard(pc) else Commands.store_near(world, defs, pc.pos)


func _open_pack(again := false) -> void:
	var pc := world.pc_entity()
	var store = _store_here(pc)
	if not again:
		_pack_seen = {}
	# 0.24 (playtest: "split store and pack into different tabs under the same pack button").
	var gone: bool = store == null and again and _pack_tab == "store" and _pack_kind != ""   # 0.62.1: the pile's last thing taken
	# 0.83.2 (the designer: "Bands should share storage"): one of your band beside you is a tab of its own
	var mates: Array = Orders.band_mates(world, pc, 1) if (pc.ai.has("follow") or pc.ai.has("sally")) else []
	var mate = null
	for m in mates:
		if _pack_tab == "mate:%d" % int(m.id):
			mate = m
	if _pack_tab.begins_with("mate:") and mate == null:
		_pack_tab = "pack"
	if store == null and not gone and _pack_tab in ["store", "kept"]:
		_pack_tab = "pack"
	var chests: Array = Chest.beside(world, defs, pc.pos)   # 0.99: a chest beside you is a tab of its own
	var chest = chests[0] if not chests.is_empty() else null
	if _pack_tab == "chest" and chest == null:
		_pack_tab = "pack"
	var kind: String = String(defs.get_def("structures", store.type).label).to_lower() if store != null else (_pack_kind if gone else "")
	_pack_kind = kind
	var underfoot: bool = store != null and Commands.pile_at(world, defs, pc.pos) == store   # 0.62.1: a pile where you stand: what goes on it is dropped
	if _pack_tab == "kept" and _kept_place(store) == "":
		_pack_tab = "store" if store != null else "pack"
	if mate != null:
		sheet.open("%s's pack · %.1f of %.0f kg" % [mate.name, Inventory.weight(defs, mate.inventory), Inventory.carry_limit(defs, mate)])
	elif _pack_tab == "chest":
		sheet.open(_cap(Chest.whose_words(world, defs, chest, pc)))
	elif _pack_tab == "store":
		sheet.open(("The %s's hold" if store != null and Rafts.aboard(pc) else "The %s's store") % kind)   # (0.77: a longship's hold)
	elif _pack_tab == "kept":
		sheet.open("Where things are kept")
	else:
		sheet.open("Pack & Storage · %.1f of %.0f kg" % [Inventory.weight(defs, pc.inventory), Inventory.carry_limit(defs, pc)])
	if store != null or gone or not mates.is_empty() or chest != null:
		sheet.pin(true)   # 0.62.1: the tabs above the list, so their coming moves no row
		sheet.min_frac = 1.0   # 0.92.1: a tabbed sheet opens full height
		var tabs := HBoxContainer.new()
		tabs.add_theme_constant_override("separation", 6)
		var tab_list := [["pack", "Pack (%d)" % pc.inventory.size()]]
		if store != null or gone:
			tab_list.append(["store", "%s (%d)" % [_cap(kind), store.storage.size() if store != null else 0]])
		for m in mates:   # 0.83.2
			tab_list.append(["mate:%d" % int(m.id), String(m.name)])
		if chest != null:   # 0.99
			tab_list.append(["chest", "Chest (%d)" % chest.storage.size() if Chest.may_open(world, defs, chest, pc) else "Chest"])
		if _kept_place(store) != "":   # 0.66.1 (playtest: "'Where things are kept here' - split that into its own sheet. [Pack] [Forge] [Storage]")
			tab_list.append(["kept", "Storage"])
		for t in tab_list:
			var which: String = t[0]
			var b := UI.button(t[1], func():
				_pack_tab = which
				_open_pack())
			b.toggle_mode = true
			b.set_pressed_no_signal(_pack_tab == which)
			b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			b.clip_text = true   # 1.2.2 (pack_tabs_fit): four tabs' words had widened the sheet past the screen
			b.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
			tabs.add_child(b)
		sheet.add(tabs)
		sheet.pin(false)
	if mate != null:
		_mate_rows(pc, mate, again)
	elif _pack_tab == "chest":
		_chest_rows(pc, chest, again)
	elif gone and _pack_tab == "store":
		sheet.heading("In the %s" % kind)
		sheet.note("Nothing left: you took the last of it, and the %s is gone." % kind, Palette.MUTED)
		for st in _pack_list([], "store", true):
			_none_left_row(st, "Take")
	elif _pack_tab == "pack":
		# 0.66.1 (playtest: "'Armour - walking at 98% pace', 'Still in your pack, kept further off',
		# 'Tap store for one, hold for how many'. Just get rid of all that text."): a loaded cart's
		# pace is a chip, [handcart] 70%; the armour's is on the Character sheet; the hints are gone
		var cart_chips := _cart_chips(pc)
		if not cart_chips.is_empty():
			sheet.chip_line(cart_chips)
		var own_food := _pack_food_chips(pc)   # 0.91.1 (playtest: "Show how many days of food I have for myself in my pack, same icon and format as stores")
		if not own_food.is_empty():
			sheet.chip_line(own_food)
		_put_away_row(pc, store)   # 0.58: everything in its place, in one tap
		var put := "Store" if store != null and not underfoot else "Drop"  # nowhere to keep it: put it down (a pile where you stand; 0.62.1: or onto the one there)
		_for_them_row(pc, store if put == "Store" else null)   # 0.99 (chores_regard)
		# 0.65 (phase 2; playtest: "an Unequip leaves the slot empty while the piece stays carried"):
		# what is worn and in hand, folded (closed at first), each with Unequip; then what is only
		# carried, under its heading, each piece that can be worn or held with Equip. Nothing equipped is in Carried.
		var on := _equipped(pc)
		var counts := _equipped_counts(pc, on)
		var on_count: Dictionary = counts[0]
		var on_belt: Dictionary = counts[1]
		sheet.begin_fold("Equipped (%d)%s" % [on.size(), _equipped_sum(pc)], "pack:equipped")
		# 0.68 (playtest: "shows every slot, including empty ones, as a greyed outline with the slot's
		# picture"): the slots in order, each its piece or, empty, its outline; holding an empty one
		# says what goes there and how each is made
		var by_slot := {}
		for r in on:
			by_slot[String(r.get("slot", ""))] = r
		var rows := []
		for slot in SlotArt.slots(defs):
			rows.append(by_slot[slot] if by_slot.has(slot) else {"empty": slot})
		for r in on:
			if not String(r.get("slot", "")) in SlotArt.slots(defs):
				rows.append(r)
		for r in rows:
			if r.has("empty"):
				_empty_slot_row(String(r.empty))
				continue
			var item := String(r.item)
			var q := int(r.q)
			var en_st: Dictionary = r.get("en", {})
			var cmd: Dictionary = r.off
			sheet.next_info = func(): _item_card(item, q, en_st)
			sheet.next_thumb = _item_thing(item, q, 0, String(r.get("badge", "")), "", true, en_st)
			sheet.next_chips = r.get("chips", [])   # 0.68: the pouch's [coin] 43/60
			sheet.row("%s%s · %s" % [_cap(Quality.words(defs, item, q)), _en_mark({"en": en_st}) if not en_st.is_empty() else "", String(r.role)], "Unequip", func():
				if _command(cmd):
					hud.toast("%s: back in the pack." % _cap(Quality.words(defs, item, q)), Palette.MUTED)
				_open_pack(), Palette.GOOD)
		sheet.end_fold()
		if Magic.keeping(world, pc):   # 0.31+: whether the keep spell is still holding the pack
			sheet.note("Kept by a spell: nothing here spoils for %s." % _duration(int((int(pc.keep_until) - world.time) / 60)), Palette.GOOD)
		var carried := _pack_list(pc.inventory, "pack", again)
		var shown := 0
		# (Carried is a heading, always open, its rows straight in the list as before: a tap's redraw keeps
		# the row under the thumb (0.62.1's anchor), which rows inside a fold box missed for a frame)
		sheet.heading("Carried")
		for st in carried:
			if bool(st.get("ghost", false)):
				_none_left_row(st, put)
				shown += 1
				continue
			var item: String = st.item
			var q: int = Inventory.grade(st)  # 0.30: the row is one grade of the thing, and so is what it moves
			var en_st: Dictionary = Inventory.en_of(st)   # 0.64: and one enchantment (or none)
			var en_id := _en_id(st)
			var qty: int = int(st.qty) - int(on_count.get(_piece_key(item, q, en_id), 0))
			if on_belt.has(item) and qty > 0:   # 0.94: (the belt's, from the stacks in the pack's order, whatever their grade)
				var belted := mini(qty, int(on_belt[item]))
				on_belt[item] = int(on_belt[item]) - belted
				qty -= belted
			if qty <= 0:
				continue
			shown += 1
			var left: Dictionary = st.duplicate()
			left["qty"] = qty
			var equip := _equip_cmd(item, q)
			var pk := Inventory.plan_of(st)   # 0.68: a written plan: which (its card, its command)
			sheet.next_info = func(): _stack_card(item, q, en_st, pk)
			if _is_gear(item):
				sheet.next_thumb = _item_thing(item, q, 0, Arms.badge(defs.get_def("items", item).weapon, q) if defs.get_def("items", item).has("weapon") else "", "", true, en_st)
			if _both_ways(item):   # 0.69.1: a knife: the tool slot or the hand, asked
				sheet.next_extra = {"text": "Equip", "act": func(): _open_equip_choice(item, q)}
			elif not equip.is_empty():
				sheet.next_extra = {"text": "Equip", "act": func():
					if _command(equip):
						hud.toast("%s: %s." % [_cap(Quality.words(defs, item, q)), "worn" if String(equip.type) == "wear" else "in hand"], Palette.GOOD)
					_open_pack()}
			sheet.row(_stack_words(left) + _caster_mark(pc, item, q), put, func():
				_command({"type": put.to_lower(), "item": item, "qty": 1, "q": q, "en": en_id, "plan": pk})
				_open_pack(true), Palette.TEXT, func(): _open_quantity(item, qty, put, q), _stack_icon(st))
		if shown == 0:
			sheet.note("Nothing else.", Palette.MUTED)
	elif _pack_tab == "kept":
		_kept_rows(_kept_place(store), null)
	else:
		_fill_bar_row(store)   # 0.58: how full it is (it was a bar on the map)
		var days := _food_days(store)
		if world.time < int(store.get("keep_until", 0)):   # 0.31+ (0.66.1: [Keep] 3 days, and nothing once it has worn off)
			sheet.chip_line([{"icon": Pictures.of(defs, "spell:keep"), "text": _duration(int((int(store.keep_until) - world.time) / 60)), "tone": "good"}])
		if days >= 0.0:  # 0.24 (playtest: "how many days of food we have")
			# 0.66.1 (playtest: "'Food in the 11 stores here - about 88 days for the 7 who live here (less
			# than a day of it in this one)'. Replace that with <food>: 88 days for <people>x7"): every
			# store at home, as before; the animals' feed the same way after it (0.54.2)
			var eaters := maxi(1, _eaters(store))
			sheet.chip_line([{"id": "food", "text": _food_days_words(days), "tone": "good" if days >= 5.0 else ("" if days >= 2.0 else "bad")},
					{"text": "for"}, {"id": "people", "text": "×%d" % eaters}])
			if days <= 0.0:
				sheet.note("No food in the stores.", Palette.DANGER)   # 0.94: none at all, said so (it read "less than a day")
			_feed_note(String(world.map.place_at(Vector2i(store.pos[0], store.pos[1])).get("id", "")))
		if int(store.get("mice", 0)) >= 50:   # 0.50 (systems/vermin.gd): [mouse] −3%/day
			sheet.chip_line([{"id": "mice", "text": "−%s%%/day" % _num(snappedf(Vermin.loss_share(defs, store) * 100.0, 0.1)), "tone": "bad" if int(store.get("mice", 0)) >= 300 else ""}])
		var theirs := Theft.owner(world, defs, store, pc)  # 0.22: whose store this is
		if theirs == "":
			sheet.heading("In the %s" % kind)
		else:
			# Someone else's: said in red, every row marked, and nothing taken without a second tap.
			var whose := EventText._place(world, theirs)
			sheet.heading("%s's %s · not yours" % [whose, kind])
			sheet.note("Taking from it is stealing.", Palette.DANGER)
		if theirs == "":   # 0.58: what this store keeps, and where everything else is
			# 0.62.1 (playtest: "Pile takes anything: what isn't food or firewood comes here before
			# the huts" in the woods): a pile is nobody's store; it holds what's put down on it
			# 0.66.1 (playtest: "'Forge keeps hide, pike haft, poles...' Just replace all that with icons. Remove
			# 'the household puts them here before anywhere else'"): what it keeps, as pictures
			if not Commands.is_loose(defs, store):
				var kept_items := _keeps_items(store)
				if not kept_items.is_empty():
					sheet.chip_line([{"text": "Keeps"}] + kept_items.map(func(it): return {"icon": UI.icon(defs, String(it))}))
		var stored := _pack_list(store.storage, "store", again)
		if stored.is_empty():
			sheet.note("Nothing stored.")
		_take_all_row(store, theirs)   # 0.72 (playtest: "When opening a pile or store — a 'take all' button")
		for st in stored:
			if bool(st.get("ghost", false)):
				_none_left_row(st, "Take")
				continue
			var item: String = st.item
			var qty: int = st.qty
			var mine: int = mini(Theft.kept(store, pc, item), qty) if theirs != "" else qty
			var q: int = Inventory.grade(st)
			var en_st: Dictionary = Inventory.en_of(st)   # 0.64
			var en_id := _en_id(st)
			var spk := Inventory.plan_of(st)   # 0.68: a written plan
			var about := func(): _stack_card(item, q, en_st, spk)
			if mine > 0:  # yours (your own store, or what you left in theirs): taken as ever
				sheet.next_info = about
				var words: String = _stack_words(st) if theirs == "" else "%s · %d kept for you" % [_stack_words(st), mine]
				# 0.57 (playtest: "if I hold down Take in a store I should be able to take all"): a
				# hold took the lot. 0.63 (playtest: a hold "took as many as the pack could hold... but
				# the hint line still says hold to choose how many"): a hold opens the how-many picker,
				# as Store's does, set to as many as the pack has room for: the lot is one more tap.
				sheet.row(words, "Take", func():
					_command({"type": "take", "item": item, "qty": 1, "q": q, "en": en_id, "plan": spk})
					_open_pack(true), Palette.TEXT, func(): _open_quantity(item, mine, "Take", q, _take_room(item, mine)), _stack_icon(st))
			if theirs != "" and qty > mine:
				var left: int = qty - mine
				sheet.next_info = about
				sheet.row("%s · theirs" % (_stack_words(st) if mine == 0 else "%d more" % left), "Steal", func():
					_open_steal(item, 1, left), Palette.DANGER, func(): _open_quantity(item, left, "Steal"), UI.icon(defs, item))
	sheet.fit()


## 0.99 (chores_regard; designer 2026-12-22: "always theirs"): at another household's store, one line
## says how what you store there goes: water, firewood, food, or their animals' feed is theirs (a hand
## lent: Kindness.stored_for); anything else is kept for you (as since 0.22, taken back freely).
func _for_them_row(pc, store) -> void:
	var theirs: String = Theft.owner(world, defs, store, pc) if store != null else ""
	if theirs == "":
		return
	sheet.note("Water, firewood, food, or feed you store here is %s's: a hand lent. Anything else is kept for you." % EventText._place(world, theirs), Palette.GOOD)


## 0.99 (systems/chest.gd): a chest beside you. Yours (or nobody's): what is in it, each with Take;
## what you carry, each with Store; and Take it up. Someone else's: locked, with Break it open and
## Carry it off, each through the second tap (`_open_steal_chest`).
func _chest_rows(pc, c, again: bool) -> void:
	var cid := int(c.id)
	var slots := int(defs.get_def("structures", String(c.type)).storage.slots)
	if not Chest.may_open(world, defs, c, pc):
		sheet.heading("%s · not yours" % _cap(Chest.whose_words(world, defs, c, pc)))
		sheet.note("Locked: only %s can open it. Breaking it open or carrying it off is stealing." % Chest._holder_name(world, defs, c), Palette.DANGER)
		var fw := Chest.force_refusal(world, defs, pc, c, true)
		sheet.nav("Break it open", fw if fw != "" else "About %d minutes, and it's loud." % Chest.FORCE_MINUTES, fw == "", func(): _open_steal_chest(cid, "force"))
		var cw := Chest.carry_refusal(world, defs, pc, c, true)
		sheet.nav("Carry it off (%s kg)" % Chest._kg(Chest.load_weight(defs, c)), cw if cw != "" else "Chest and all, into your pack.", cw == "", func(): _open_steal_chest(cid, "carry"))
		return
	sheet.heading("In %s · %d of %d kinds" % [Chest.whose_words(world, defs, c, pc), c.storage.size(), slots])
	var stored := _pack_list(c.storage, "chest", again)
	if stored.is_empty():
		sheet.note("Nothing in it.", Palette.MUTED)
	for st in stored:
		if bool(st.get("ghost", false)):
			_none_left_row(st, "Take")
			continue
		var item: String = st.item
		var q: int = Inventory.grade(st)
		var en_id := _en_id(st)
		var en_st: Dictionary = Inventory.en_of(st)
		sheet.next_info = func(): _stack_card(item, q, en_st, Inventory.plan_of(st))
		sheet.row(_stack_words(st), "Take", func():
			_command({"type": "take", "item": item, "qty": 1, "q": q, "en": en_id, "at": cid})
			_open_pack(true), Palette.TEXT, Callable(), _stack_icon(st))
	sheet.heading("Put in from your pack")
	# 0.99.1 (the designer: "'Put in from your pack' in the chest screen should have the same collapsed
	# 'Equipped' group as the pack does, so I know if what I'm putting in the chest is worn or not"):
	# what is worn and in hand, folded (closed at first) as the pack's is, each with Store; then what
	# is only carried, less those pieces, as the pack's Carried
	var on := _equipped(pc)
	var counts := _equipped_counts(pc, on)
	var on_count: Dictionary = counts[0]
	var on_belt: Dictionary = counts[1]
	var shown := 0
	if not on.is_empty():
		sheet.begin_fold("Equipped (%d)%s" % [on.size(), _equipped_sum(pc)], "chest:equipped")
		for r in on:
			var e_item := String(r.item)
			if e_item == Chest.ITEM:
				continue
			var e_q := int(r.q)
			var e_en: Dictionary = r.get("en", {})
			var e_en_id := String(e_en.get("id", ""))
			shown += 1
			sheet.next_info = func(): _item_card(e_item, e_q, e_en)
			sheet.next_thumb = _item_thing(e_item, e_q, 0, String(r.get("badge", "")), "", true, e_en)
			sheet.row("%s%s · %s" % [_cap(Quality.words(defs, e_item, e_q)), _en_mark({"en": e_en}) if not e_en.is_empty() else "", String(r.role)], "Store", func():
				_command({"type": "store", "item": e_item, "qty": 1, "q": e_q, "en": e_en_id, "at": cid})
				_open_pack(true), Palette.GOOD)
		sheet.end_fold()
	for st in _pack_list(pc.inventory, "chest_in", again):
		if bool(st.get("ghost", false)):
			continue
		var item: String = st.item
		if item == Chest.ITEM:
			continue
		var q: int = Inventory.grade(st)
		var en_id := _en_id(st)
		var qty: int = int(st.qty) - int(on_count.get(_piece_key(item, q, en_id), 0))
		if on_belt.has(item) and qty > 0:
			var belted := mini(qty, int(on_belt[item]))
			on_belt[item] = int(on_belt[item]) - belted
			qty -= belted
		if qty <= 0:
			continue
		var left: Dictionary = st.duplicate()
		left["qty"] = qty
		shown += 1
		sheet.row(_stack_words(left), "Store", func():
			_command({"type": "store", "item": item, "qty": 1, "q": q, "en": en_id, "at": cid})
			_open_pack(true), Palette.TEXT, Callable(), _stack_icon(st))
	if shown == 0:
		sheet.note("Nothing to put in.", Palette.MUTED)
	var why := Chest.carry_refusal(world, defs, pc, c)
	sheet.action("Take it up (%s kg)" % Chest._kg(Chest.load_weight(defs, c)), why if why != "" else "Chest and all, into your pack: set it down again indoors.", why == "", func():
		if _command({"type": "carry_chest", "at": cid}):
			hud.toast("The chest is in your pack.", Palette.MUTED)
		_open_pack())


## 0.99: the second tap before breaking a chest open (`how` "force") or carrying it off ("carry"):
## whose it is, who would hear or see, "Leave it" first.
func _open_steal_chest(cid: int, how: String) -> void:
	var pc := world.pc_entity()
	var c = Chest.by_id(world, cid)
	if c == null or not Chest.is_chest(defs, c) or Chest.may_open(world, defs, c, pc):
		_open_pack()
		return
	var force := how == "force"
	sheet.open("Break it open?" if force else "Carry it off?")
	sheet.note("It's %s, and it isn't yours." % Chest.whose_words(world, defs, c, pc), Palette.TEXT)
	var at := Vector2i(int(c.pos[0]), int(c.pos[1]))
	var w := Theft.watchers(world, Chest.household(world, defs, c), at, pc.id, null, Chest.NOISE_WITHIN if force else Theft.SEEN_WITHIN)
	var seen: Array = w[0]
	if not seen.is_empty():
		sheet.note("%s %s %s. They will know it was you, think far less of you, and tell the others." % [
				Words.and_list(seen.map(func(m): return String(m.name))), "is" if seen.size() == 1 else "are", "near enough to hear it" if force else "watching"], Palette.DANGER)
	elif not (w[1] as Array).is_empty():
		sheet.note("Nobody is close enough to %s, but %s %s about and knows you're here." % ["hear" if force else "see",
				Words.and_list((w[1] as Array).map(func(m): return String(m.name))), "is" if (w[1] as Array).size() == 1 else "are"], Palette.HEARTH)
	else:
		sheet.note("Nobody is awake to %s. It will be missed, and they won't know who." % ("hear" if force else "see"), Palette.MUTED)
	sheet.nav("Leave it", "Trade for it, or ask, instead.", true, _open_pack)
	var deed := sheet.sure_action("Break it open" if force else "Carry it off", "About %d minutes of noise." % Chest.FORCE_MINUTES if force else "%s kg into your pack." % Chest._kg(Chest.load_weight(defs, c)), true, func():
		if _command({"type": "force_chest" if force else "carry_chest", "at": cid, "steal": true}):
			if force:
				sheet.close()
				_begin()
				return
			hud.toast("The chest is in your pack.", Palette.DANGER)
		_open_pack())
	Sheet.tint(deed, Palette.DANGER)
	sheet.fit()


## 0.83.2: a band-mate's pack beside you: what they carry and don't wear or hold, each with Take; then
## what you carry (not what you have on), each with Give. A move between you (`band_take`, `band_give`).
func _mate_rows(pc, mate, again: bool) -> void:
	var kept: Dictionary = Commands.band_kept(defs, mate)
	sheet.heading("In %s's pack" % mate.name)
	var shown := 0
	for st in _pack_list(mate.inventory, "mate", again):
		if bool(st.get("ghost", false)):
			_none_left_row(st, "Take")
			continue
		var item: String = st.item
		var q: int = Inventory.grade(st)
		var en_id := _en_id(st)
		var spare: int = int(st.qty) - int(kept.get(item, 0))
		if spare <= 0:
			continue
		shown += 1
		var left: Dictionary = st.duplicate()
		left["qty"] = spare
		var mid: int = int(mate.id)
		sheet.row(_stack_words(left), "Take", func():
			_command({"type": "band_take", "item": item, "qty": 1, "q": q, "en": en_id, "mate": mid})
			_open_pack(true), Palette.TEXT, Callable(), _stack_icon(st))
	if shown == 0:
		sheet.note("Nothing to spare: only what %s wears and holds." % mate.name, Palette.MUTED)
	var mine: Dictionary = Commands.band_kept(defs, pc)
	sheet.heading("Give from your pack")
	for st in _pack_list(pc.inventory, "give", again):
		if bool(st.get("ghost", false)):
			continue
		var item: String = st.item
		var q: int = Inventory.grade(st)
		var en_id := _en_id(st)
		var spare: int = int(st.qty) - int(mine.get(item, 0))
		if spare <= 0:
			continue
		var left: Dictionary = st.duplicate()
		left["qty"] = spare
		var mid: int = int(mate.id)
		sheet.row(_stack_words(left), "Give", func():
			_command({"type": "band_give", "item": item, "qty": 1, "q": q, "en": en_id, "mate": mid})
			_open_pack(true), Palette.TEXT, Callable(), _stack_icon(st))


## 0.72 (playtest: "When opening a pile or store — a 'take all' button"): what of this store is
## yours to take: every stack of your own store or a pile; of someone else's, only what was kept
## there for you (never a theft). [[item, grade, enchantment, plan, qty], ...], a cart first (taken
## up, it carries the rest), then in the store's own order.
func _takeable(store, theirs: String) -> Array:
	var pc := world.pc_entity()
	var carts := []
	var rest := []
	var left := {}   # item -> what is still kept for you (someone else's store)
	for st in store.storage:
		var item := String(st.item)
		var qty := int(st.qty)
		if theirs != "":
			if not left.has(item):
				left[item] = Theft.kept(store, pc, item)
			qty = mini(qty, int(left[item]))
			left[item] = int(left[item]) - qty
		if qty <= 0:
			continue
		var one := [item, Inventory.grade(st), _en_id(st), Inventory.plan_of(st), qty]
		if float(defs.get_def("items", item).get("carry_mult", 1.0)) > 1.0:
			carts.append(one)
		else:
			rest.append(one)
	return carts + rest


## The store tab's "Take all" row: [sack] Take all ×n. Nothing to take: no row.
func _take_all_row(store, theirs: String) -> void:
	var n := 0
	for t in _takeable(store, theirs):
		n += int(t[4])
	if n <= 0:
		return
	var keep_terse := sheet.terse
	sheet.terse = true   # (its words are held for, never under it)
	var b := sheet.compact({"icon": Pictures.stat("load"), "words": "Take all", "chips": [{"text": "×%d" % n}],
			"sub": "Everything here%s into your pack, as much as you can carry." % (" that was kept for you" if theirs != "" else ""),
			"act": func(): _take_everything()})
	b.set_meta("take_all", n)
	sheet.terse = keep_terse


## Takes the lot through the take command, a stack at a time (the same limits as one Take: weight,
## a cart's carrying, what is yours); what doesn't fit stays, and the toast says so.
func _take_everything() -> void:
	var pc := world.pc_entity()
	var store = _store_here(pc)
	if store == null:
		_open_pack(true)
		return
	var theirs := Theft.owner(world, defs, store, pc)
	var wanted := 0
	var got := 0
	for t in _takeable(store, theirs):
		var item := String(t[0])
		var before := Inventory.count(pc.inventory, item)
		wanted += int(t[4])
		var cmd := {"type": "take", "item": item, "qty": int(t[4]), "q": int(t[1]), "en": String(t[2]), "plan": String(t[3])}
		if _apply(cmd) == "":
			got += maxi(0, Inventory.count(pc.inventory, item) - before)
	if got > 0:
		dirty = true
	if got <= 0:
		hud.toast("Your pack has no room for any of it.", Palette.TEXT)
	elif got < wanted:
		hud.toast("Took %d of %d: the pack is full." % [got, wanted], Palette.TEXT, 4.0)
	else:
		hud.toast("Took all %d." % got, Palette.TEXT)
	_open_pack(true)


## 0.68: the coin item (the first item tagged coin), for the pouch's chip.
func _coin_item() -> String:
	for id in defs.ids("items"):
		if Pouch.is_coin(defs, String(id)):
			return String(id)
	return "coin"


## 0.68: the words after a coin's count where a pouch is worn: " · 43 in the pouch" (none worn: "").
func _pouch_words(pc, item: String) -> String:
	if not Pouch.is_coin(defs, item):
		return ""
	var n := int(Pouch.held(defs, pc).get(item, 0))
	return (" · %d in the pouch" % n) if n > 0 else ""


## 0.68: an empty slot's row in the Pack's Equipped: its picture greyed to an outline, "Empty ·
## shoulders", nothing to tap but the card (what goes there, how each is made).
func _empty_slot_row(slot: String) -> void:
	var title := "%s: empty" % _cap(SlotArt.role(slot))
	var body := SlotArt.card(defs, slot, func(p): return _recipe_line(p))
	var tex := SlotArt.picture(defs, slot)
	sheet.next_info = func(): sheet.describe(title, body, tex)
	sheet.next_thumb = {"tex": tex, "title": title, "body": body, "abbr": "", "tone": Palette.BORDER, "bg": Palette.PANEL, "empty": slot}
	sheet.row("Empty · %s" % SlotArt.role(slot), "", Callable(), Palette.MUTED)


## 0.62.1: `stacks` in the sheet's order, with the rows this opening showed before that are
## gone now (all dropped, stored or taken) as {item, q, qty 0, ghost}, when `again`.
func _pack_list(stacks: Array, list: String, again: bool) -> Array:
	var out := stacks.duplicate()
	var shown := {}
	for st in stacks:
		shown["%s|%d" % [st.item, Inventory.grade(st)]] = true
	if again:
		for k in _pack_seen.get(list, {}):
			if not shown.has(k):
				shown[k] = true
				out.append({"item": String(k).get_slice("|", 0), "q": int(String(k).get_slice("|", 1)), "qty": 0, "ghost": true})
	_pack_seen[list] = shown
	return _sorted_stacks(out)


## A row whose thing is all gone, greyed, where its row was.
func _none_left_row(st: Dictionary, verb: String) -> void:
	var item := String(st.item)
	var q := Inventory.grade(st)
	var b: Button = sheet.row("%s · none left" % (String(defs.get_def("items", item).label) if q <= 0 else _cap(Quality.words(defs, item, q))), verb, func(): pass, Palette.MUTED, Callable(), UI.icon(defs, item))
	if b != null:
		b.disabled = true


## 0.65 (phase 2; playtest, agreed: "an Unequip leaves the slot empty while the piece stays carried,
## until they equip something"): what `pc` has on and in hand, a row each, in the gear strip's
## order: the weapon for close up, the one to shoot, the shield, each place worn, the tool held.
## Each {key (_piece_key), item, q, en, role (the words after the name), badge, off (the command
## that takes it off: `wield {kind, none}`, `wear {slot, none}`, `equip_tool ""`)}. 0.60.1's "Choose
## what to wear" sheet is folded into the Pack: Equip on any piece carried wears it (Needs.chosen).
const WEAR_ROLES := {"body": "body", "cloak": "shoulders", "head": "head", "feet": "feet", "hands": "hands"}

## 0.65+: what is equipped, by piece (one piece: an axe in hand and in the tool slot is one axe), the
## coin in the pouch (0.68), and what is on the belt by item (0.94): [on_count, on_belt]. Carried
## rows take these off their stacks (the pack's Carried, 0.99.1: the chest's put-in list).
func _equipped_counts(pc, on: Array) -> Array:
	var on_count := {}
	for r in on:
		on_count[String(r.key)] = 1
	var in_purse: Dictionary = Pouch.held(defs, pc)
	for c in in_purse:
		on_count[_piece_key(String(c), 0, "")] = int(in_purse[c])
	var on_belt := {}
	for row in Belt.held(defs, pc):
		on_belt[String(row[0])] = int(row[1])
	return [on_count, on_belt]


func _equipped(pc) -> Array:
	var out := []
	for kind in ["melee", "ranged"]:
		var h: Dictionary = Arms.hand(defs, pc, kind)
		if h.is_empty() or String(h.get("item", "")) == "":
			continue
		var en: Dictionary = h.get("en", {})
		out.append({"key": _piece_key(String(h.item), int(h.q), String(en.get("id", ""))), "item": String(h.item), "q": int(h.q), "en": en, "slot": kind,
				"role": "in hand" if kind == "melee" else "to shoot", "badge": Arms.badge(h.get("weapon", {}), int(h.q)), "off": {"type": "wield", "kind": kind, "none": true}})
	# 0.66 (playtest: "with a two-handed weapon the shield isn't in hand, but its icon still
	# shows at the top"): the shield is equipped only while the way they fight leaves a hand for it
	# (Arms.shield_held, the very test the armour and its weight are taken with); else it is carried.
	var sh: Dictionary = Arms.shield_held(defs, pc, Combat.effective_method(world, defs, pc))
	if not sh.is_empty():
		var sq := 0
		for st in pc.inventory:   # (its grade: the stack it is, its enchantment matched)
			if String(st.item) == String(sh.item) and Inventory.en_of(st) == sh.get("en", {}):
				sq = Inventory.grade(st)
				break
		var sen: Dictionary = sh.get("en", {})
		out.append({"key": _piece_key(String(sh.item), sq, String(sen.get("id", ""))), "item": String(sh.item), "q": sq, "en": sen, "slot": "shield",
				"role": "shield", "off": {"type": "wield", "kind": "shield", "none": true}})
	var on: Dictionary = Needs.worn(defs, pc)
	var on_q: Dictionary = Needs.worn_grades(defs, pc)
	var on_st: Dictionary = Needs.worn_stacks(defs, pc)
	for slot in SlotArt.slots(defs):   # 0.68: every place the data has clothing for
		if not on.has(slot) or slot in ["melee", "ranged", "shield", "tool", "pouch", "belt"]:
			continue
		var it := String(on[slot])
		var st_on: Dictionary = on_st.get(slot, {})
		var q := int(st_on.get("q", 0)) if String(st_on.get("item", "")) == it else int(on_q.get(slot, 0))
		var en: Dictionary = Inventory.en_of(st_on)
		out.append({"key": _piece_key(it, q, String(en.get("id", ""))), "item": it, "q": q, "en": en, "slot": slot, "role": String(WEAR_ROLES.get(slot, slot)),
				"off": {"type": "wear", "slot": slot, "none": true}})
	var th := Tools.held(defs, pc)
	if th != "":
		var tq := 0
		var ten: Dictionary = {}
		for st in pc.inventory:   # (the best of it carried, as the strip shows it)
			if String(st.item) == th and Inventory.grade(st) >= tq:
				tq = Inventory.grade(st)
				ten = Inventory.en_of(st)
		out.append({"key": _piece_key(th, tq, String(ten.get("id", ""))), "item": th, "q": tq, "en": ten, "slot": "tool", "role": "tool", "off": {"type": "equip_tool", "item": ""}})
	var purse := Pouch.worn(defs, pc)   # 0.68: the coin pouch (systems/pouch.gd), with the coin it holds of its size
	if purse != "":
		out.append({"key": _piece_key(purse, 0, ""), "item": purse, "q": 0, "en": {}, "slot": "pouch", "role": "pouch",
				"chips": [{"icon": UI.icon(defs, _coin_item()), "text": "%d/%d" % [Pouch.held_count(defs, pc), Pouch.size_of(defs, purse)], "tone": ""}],
				"badge": "%d/%d" % [Pouch.held_count(defs, pc), Pouch.size_of(defs, purse)], "off": {"type": "wear", "slot": "pouch", "none": true}})
	var belt := Belt.worn(defs, pc)   # 0.92: the potion belt (systems/belt.gd), what is on it
	if belt != "":
		out.append({"key": _piece_key(belt, 0, ""), "item": belt, "q": 0, "en": {}, "slot": "belt", "role": "belt",
				"chips": _belt_chips(pc, belt), "badge": "%d/%d" % [Belt.held_count(defs, pc), Belt.size_of(defs, belt)], "off": {"type": "wear", "slot": "belt", "none": true}})
	return out


## 0.92: a belt's chips: each potion on it (its picture and how many), or the empty places.
func _belt_chips(e, belt: String) -> Array:
	var out := []
	for row in Belt.held(defs, e):
		out.append({"icon": UI.icon(defs, String(row[0])), "text": str(int(row[1])), "tone": ""})
	if out.is_empty():
		out.append({"text": "0/%d" % Belt.size_of(defs, belt), "tone": ""})
	return out


static func _piece_key(item: String, q: int, en_id: String) -> String:
	return "%s|%d|%s" % [item, q, en_id]


## The Equipped fold's words after its count: " · warmth +12, armour 2".
func _equipped_sum(pc) -> String:
	var warmth := int(Needs.carried_property(defs, pc, "insulation"))
	var armour: int = Combat.armour_of(defs, pc)
	var bits := PackedStringArray()
	if warmth > 0:
		bits.append("warmth +%d" % warmth)
	if armour > 0:
		bits.append("armour %d" % armour)
	return (" · " + ", ".join(bits)) if not bits.is_empty() else ""


## A piece of gear: something worn in a place, a weapon, a shield, a tool for the tool slot. Drawn
## as the gear strip draws it (view/gear_marks.gd), in the Pack and the store.
func _is_gear(item: String) -> bool:
	var d: Dictionary = defs.get_def("items", item)
	return (String(d.get("slot", "")) != "" and "clothing" in d.get("tags", [])) or d.has("weapon") or int(d.get("block", 0)) > 0 or Tools.takes_slot(defs, item) or Pouch.is_pouch(defs, item) or Belt.is_belt(defs, item)


## 0.69.1 (playtest: "can't store a knife in the armoury though it's a weapon. Putting a knife in the
## tool slot unequips his weapon. A knife is a tool AND a weapon"): a piece that goes in the tool
## slot and is a weapon too. Its Equip used to take it into the hand (`wield`), which put the
## weapon held back in the pack; now Equip asks: the tool slot (the weapon in hand stays, and the
## knife dresses game and cuts thatch) or in hand to fight with. Two rows, a picture each.
func _both_ways(item: String) -> bool:
	var d: Dictionary = defs.get_def("items", item)
	return Tools.takes_slot(defs, item) and d.has("weapon") and String(d.weapon.get("kind", "")) in ["melee", "ranged"]


func _open_equip_choice(item: String, q: int) -> void:
	var label := _cap(Quality.words(defs, item, q))
	var kind := String(defs.get_def("items", item).weapon.kind)
	sheet.open("Equip · %s" % label)
	var held := Tools.held(defs, world.pc_entity())
	var in_hand := String(Arms.hand(defs, world.pc_entity(), kind).get("item", ""))
	var tool_sub := "for work" + ((" · %s stays in hand" % String(defs.get_def("items", in_hand).label).to_lower()) if in_hand != "" and in_hand != item else "")
	sheet.action("Tool", tool_sub, held != item, func():
		if _command({"type": "equip_tool", "item": item}):
			hud.toast("%s: your tool." % label, Palette.GOOD)
		_open_pack(), "", SlotArt.picture(defs, "tool"))
	sheet.action("In hand", "to fight with" + ((" · in place of the %s" % String(defs.get_def("items", in_hand).label).to_lower()) if in_hand != "" and in_hand != item else ""),
			in_hand != item, func():
		if _command({"type": "wield", "item": item, "q": q}):
			hud.toast("%s: in hand." % label, Palette.GOOD)
		_open_pack(), "", SlotArt.picture(defs, kind))
	sheet.nav("Back", "", true, func(): _open_pack())
	sheet.fit()


## The command that puts a carried piece on or in hand ({} when it is neither): clothing for a
## place `wear`, a weapon or a shield `wield` (Arms.chosen), a tool for the slot `equip_tool`.
func _equip_cmd(item: String, q: int) -> Dictionary:
	var d: Dictionary = defs.get_def("items", item)
	if String(d.get("slot", "")) != "" and "clothing" in d.get("tags", []):
		return {"type": "wear", "item": item, "q": q}
	if d.has("weapon") and String(d.weapon.get("kind", "")) in ["melee", "ranged"]:
		return {"type": "wield", "item": item, "q": q}
	if int(d.get("block", 0)) > 0:
		return {"type": "wield", "item": item, "q": q}
	if Tools.takes_slot(defs, item):
		return {"type": "equip_tool", "item": item}
	if Pouch.is_pouch(defs, item) or Belt.is_belt(defs, item):   # 0.68: a coin pouch is worn as clothing is (0.92: and a potion belt)
		return {"type": "wear", "item": item, "q": q}
	return {}


## 0.58: a staff or idol a Magic stance holds is " · in hand" in Carried (it is no weapon's hand).
func _caster_mark(pc, item: String, q: int) -> String:
	var d: Dictionary = defs.get_def("items", item)
	if d.has("caster") and not d.has("weapon") and _held_mark(pc, item, q) == " · in hand":
		return " · in hand"
	return ""


## 0.58 (playtest: "Store from the pack could offer 'Put away where it belongs'"): at a store at
## home, one row that puts each thing in the pack where the household keeps it (the villagers'
## own rule, Places.store_for), all but what you wear and hold; 0.61: into the stores within
## Buildings.PUT_AWAY_REACH, saying what stays and where it belongs.
func _put_away_row(pc, store) -> void:
	if store == null or Commands.is_loose(defs, store) or Theft.owner(world, defs, store, pc) != "":
		return
	var home := Places.home_area(world, pc)
	if home.size == Vector2i.ZERO or not Places.on_outskirts(world, home, Vector2i(int(store.pos[0]), int(store.pos[1]))):
		return
	var rows: Array = Buildings.put_away_list(defs, pc)
	if rows.is_empty():
		return
	var n := 0
	for p in Buildings.put_away_plan(world, defs, pc):
		if p.to != null:
			n += int(p.qty)
	var near := _put_away_preview(pc, rows)
	if n == 0 or near == "":   # 0.66.1: nothing belongs nearby: no row, no words
		return
	# 0.66.1: [picture] "Put away" ×n, where each goes held for (the long words)
	var words := "%d thing%s, each to the store that keeps it, if it's within %d tiles of you%s. What you wear and hold stays%s." % [n, "" if n == 1 else "s", Buildings.PUT_AWAY_REACH, near, ", and the coin in your pouch" if Pouch.worn(defs, pc) != "" else ""]
	var far := _put_away_far(pc)
	var keep_terse := sheet.terse
	sheet.terse = true   # (its words are held for, never under it)
	sheet.compact({"icon": Pictures.of(defs, "structure:" + String(store.type)), "words": "Put away", "chips": [{"text": "×%d" % n}],
			"sub": words + ((" " + far) if far != "" else ""),
			"act": func():
				if _command({"type": "put_away"}):
					# 0.85 (playtest: "Put away notification is way too long. Remove what I haven't put away
					# and just state what I have put away"): what went where, nothing else (the sheet's row
					# still says what belongs out of reach)
					hud.toast(_put_away_words(), Palette.TEXT, 4.0)
				_open_pack()})
	sheet.terse = keep_terse


## 0.59 (playtest: the note named "the armoury's arms" at Hearthfold, which has no armoury):
## where this pack's things would go, from the stores at home there are (0.61: within reach,
## Buildings.put_away_plan, the very rule Put away follows): " (the forge: iron; the huts:
## berries, firewood and 2 more)".
func _put_away_preview(pc, rows: Array) -> String:
	var by := {}
	var order := []
	var wanted := {}
	for r in rows:
		wanted[String(r[0])] = true
	for p in Buildings.put_away_plan(world, defs, pc):
		if p.to == null or not wanted.has(String(p.item)):
			continue
		var s: Dictionary = p.to
		var r := [String(p.item)]
		var label := String(defs.get_def("structures", s.type).label).to_lower()
		if not by.has(label):
			by[label] = []
			order.append(label)
		var w: String = defs.item_words(String(r[0]), 2)
		if not w in by[label]:
			by[label].append(w)
	var bits := PackedStringArray()
	for label in order:
		var things: Array = by[label]
		var shown := ", ".join(things.slice(0, 3)) + ((" and %d more" % (things.size() - 3)) if things.size() > 3 else "")
		bits.append("the %s: %s" % [label, shown])
	return (" (" + "; ".join(bits) + ")") if not bits.is_empty() else ""


## 0.61: what of the pack belongs in a store out of Put away's reach, and where (Buildings.far_words), or "".
func _put_away_far(pc) -> String:
	var far := {}
	for p in Buildings.put_away_plan(world, defs, pc):
		if p.to == null and p.belongs != null:
			var sid := int(p.belongs.id)
			if not far.has(sid):
				far[sid] = []
			if not String(p.item) in far[sid]:
				far[sid].append(String(p.item))
	return Buildings.far_words(world, defs, pc, far)


## The toast after Put away: where the things went ("Into the forge: iron; the storehouse: poles, hay").
func _put_away_words() -> String:
	var by := {}
	var order := []
	for i in range(world.events.size() - 1, -1, -1):
		var ev = world.events[i]
		if ev.kind != "stored" or int(ev.t) != world.time or not world.pc in ev.who:
			break
		var sid := int(ev.data.get("in", -1))
		if not by.has(sid):
			by[sid] = []
			order.push_front(sid)
		by[sid].push_front(String(defs.get_def("items", String(ev.data.item)).label).to_lower())
	var bits := PackedStringArray()
	for sid in order:
		var label := "store"
		for s in world.structures:
			if int(s.id) == sid:
				label = String(defs.get_def("structures", s.type).label).to_lower()
		bits.append("the %s: %s" % [label, ", ".join(by[sid])])
	return ("Put away. " + _cap("; ".join(bits)) + ".") if not bits.is_empty() else "Put away."


## 0.58: under a store's own things, where everything else at home is kept (Buildings.kept_where),
## a line a store; tap one to read its sheet.
func _kept_rows(place_id: String, here) -> void:
	# 0.66.1 (playtest: "Use icons - instead of 'Stone granary: barley 1645, turnip 1409' do 'Stone
	# Granary: <barley>x1645 <turnip>x1409'"): its own tab (Storage), a store a line and its things as
	# chips under it, the most first
	if place_id == "":
		return
	var area := Places.area(world, place_id)
	var rows: Array = Buildings.kept_where(world, defs, area)
	for r in rows:
		var s: Dictionary = r[0]
		if here != null and s == here:
			continue
		var label := String(defs.get_def("structures", s.type).label)
		sheet.note("%s · %s" % [label, Places.bearing(area, Vector2i(int(s.pos[0]), int(s.pos[1])))], Palette.TEXT if not s.storage.is_empty() else Palette.MUTED, Pictures.of(defs, "structure:" + String(s.type)))
		var by := {}
		for st in s.storage:
			by[String(st.item)] = int(by.get(String(st.item), 0)) + int(st.qty)
		var ids: Array = by.keys()
		ids.sort_custom(func(a, b): return int(by[a]) > int(by[b]) or (int(by[a]) == int(by[b]) and String(a) < String(b)))
		if ids.is_empty():
			sheet.chip_line([{"text": "empty"}])
		else:
			sheet.chip_line(ids.map(func(id): return {"icon": UI.icon(defs, String(id)), "text": "×%d" % int(by[id])}))


## Taking something down (0.23): what it is, what comes back, and a second tap. "Leave it" first.
func _open_dismantle(structure_id: int) -> void:
	var pc := world.pc_entity()
	var s = null
	for st in world.structures:
		if int(st.id) == structure_id:
			s = st
	var why := Dismantle.refusal(world, defs, pc, s)
	if s == null:
		sheet.close()
		return
	var sd: Dictionary = defs.get_def("structures", s.type)
	var label: String = String(sd.label).to_lower()
	sheet.open("Take down the %s?" % label)
	if why != "":
		sheet.note(why, Palette.DANGER)
		sheet.action("Back", "", true, sheet.close)
		sheet.fit()
		return
	var back := Dismantle.returns(defs, s)
	sheet.note("It will be gone at once. %s" % ("%s comes back, in a pile where you stand." % _cap(EventText._items(defs, back)) if not back.is_empty() else "Nothing comes back from it."), Palette.TEXT)
	if s.has("crop") and not s.crop.is_empty():
		sheet.note("What's growing in it is lost.", Palette.DANGER)
	if Livestock.is_pen(defs, s):
		sheet.note("Animals kept in it will be loose.", Palette.HEARTH)
	sheet.action("Leave it", "", true, sheet.close)
	var deed := sheet.sure_action("Take it down", "", true, func():   # 0.69.1: and a second tap
		if _command({"type": "dismantle", "structure": structure_id}):
			hud.toast("The %s is down." % label, Palette.TEXT, 3.0)
		sheet.close())
	Sheet.tint(deed, Palette.DANGER)
	sheet.fit()


## The second tap (0.22, playtest: "I don't want to accidentally steal something"): what, from
## whom, who is watching, and two buttons. Nothing is taken until "Steal it" is tapped.
func _open_steal(item: String, qty: int, most: int) -> void:
	var pc := world.pc_entity()
	var store = Commands.store_near(world, defs, pc.pos)
	var theirs := Theft.owner(world, defs, store, pc) if store != null else ""
	if theirs == "":
		_open_pack()
		return
	var whose := EventText._place(world, theirs)
	var label: String = defs.get_def("items", item).label.to_lower()
	sheet.open("Steal from %s?" % whose)
	sheet.note("%d %s from the %s. It isn't yours." % [qty, label, defs.get_def("structures", store.type).label.to_lower()], Palette.TEXT)
	var w := Theft.watchers(world, theirs, pc.pos, pc.id)
	var seen: Array = w[0]
	var about: Array = w[1]
	if not seen.is_empty():
		sheet.note("%s %s watching. They will see it, think far less of you, and tell the others; a friendship here may not survive it." % [
				Work.list_words(seen.map(func(m): return m.name)), "is" if seen.size() == 1 else "are"], Palette.DANGER)
	elif not about.is_empty():
		sheet.note("Nobody is close enough to see, but %s %s about and knows you're here. They'll find it gone tomorrow and suspect you." % [
				Work.list_words(about.map(func(m): return m.name)), "is" if about.size() == 1 else "are"], Palette.HEARTH)
	else:
		sheet.note("Nobody is awake to see. They'll find it gone tomorrow, and won't know who.", Palette.MUTED)
	# "Leave it" comes first, where a thumb that was tapping rows would land.
	sheet.nav("Leave it", "Trade for it, or ask, instead.", true, _open_pack)
	var deed := sheet.sure_action("Steal it", "", true, func():   # 0.69.1: and a second tap
		_command({"type": "take", "item": item, "qty": qty, "steal": true})
		_open_pack())
	Sheet.tint(deed, Palette.DANGER)
	sheet.fit()


var _pack_tab := "pack"

var _almanac_seeded := false


## How many days the food in a store would feed the household it belongs to (the people
## whose home it stands in; one person if nobody's); -1 when it holds no food at all and
## nobody lives there.
## 0.38 (playtest: "a single shared food figure, e.g. there is enough food in the huts for 10
## days for the 5 people that live in the homestead"): every store of the place counts.
func _food_days(store) -> float:
	var eaters := _eaters(store)
	var place := String(world.map.place_at(Vector2i(store.pos[0], store.pos[1])).get("id", ""))
	var food: float = Places.food_at(world, defs, Places.area(world, place)) if place != "" else AI.food_in(defs, store.storage)
	food = maxf(0.0, food - Places.herd_food(world, defs, place))   # 0.57: the barley the herd will eat isn't the people's too
	if eaters == 0 and food <= 0.0:
		return -1.0
	return food / (Raids.per_day_food(defs) * maxi(1, eaters))


## 0.91.1 (playtest: "Show how many days of food I have for myself in my pack, same icon and format
## as stores"): the store's line for the pack, [food] 6 days for you: what is carried (AI.food_in, as
## a store's food is counted) over one person's day of eating. Nothing when the pack holds no food.
func _pack_food_chips(pc) -> Array:
	var food: float = AI.food_in(defs, pc.inventory)
	if food <= 0.0:
		return []
	var days: float = food / Raids.per_day_food(defs)
	return [{"id": "food", "text": _days_words(days), "tone": "good" if days >= 5.0 else ("" if days >= 2.0 else "bad")}, {"text": "for you"}]


## 0.54.2 (view/feed_words.gd): beside the food days, the feed put by for the herd at that home
## ("And about 10 days of feed for the 3 goats and 4 hens."); nothing where no animal eats from
## the store.
func _feed_note(place_id: String) -> void:
	# 0.66.1: as the people's line: [hay] 12 days for [goat]×3 [hen]×2; grazing, [goat]×3 grazing;
	# a kind that finds its own (the cat), [cat]×1 its own. Red where the feed is short.
	if place_id == "":
		return
	var fp: Dictionary = Livestock.feed_pools(world, defs, place_id)
	for p in fp.pools:
		var chips := []
		if float(p.now) > 0.0:
			var d: float = float(p.have) / float(p.now)
			var c := {"text": _days_words(d) if int(p.have) > 0 else "none", "tone": "good" if d >= 5.0 else ("" if d >= 2.0 else "bad")}
			if not p.items.is_empty():
				c["icon"] = UI.icon(defs, String(p.items[0]))
			chips.append(c)
			chips.append({"text": "for"})
		# 0.84 (art; the designer: the feed line said only "grazing" while the animals graze): the
		# coming stretch's want against what is put by, the chore board's and the season card's
		# figures (Livestock.feed_pools, as FeedWords.winter reads them): [hay] 34 of 120 for winter.
		var ahead := _fodder_chips(p)
		chips.append_array(ahead)
		for k in p.heads:
			chips.append({"icon": Pictures.of(defs, "animal:" + String(k)), "text": "×%d" % int(p.heads[k])})
		if float(p.now) <= 0.0 and (ahead.is_empty() or sheet.chips_fit(chips + [{"text": "grazing"}])):
			chips.append({"text": "grazing"})   # (kept as context while it fits on the one line)
		sheet.chip_line(chips)
	var own := []
	for k in fp.finds_own:
		var n: int = Livestock.owned(world, place_id).filter(func(a): return a.alive and a.animal == k).size()
		if n > 0:
			own.append({"icon": Pictures.of(defs, "animal:" + String(k)), "text": "×%d" % n})
	if not own.is_empty():
		sheet.chip_line(own + [{"text": "find their own"}])


## 0.84 (art): while a pool grazes, its winter's want against the feed put by, as chips
## ([hay] 34 of 120, for winter); [] while it eats from the stores (its days are said) or wants
## nothing. Green once enough is in.
func _fodder_chips(p: Dictionary) -> Array:
	if float(p.now) > 0.0 or int(p.get("want", 0)) <= 0:
		return []
	var c := {"text": "%d of %d" % [int(p.have), int(p.want)], "tone": "good" if int(p.short) == 0 else ""}
	if not p.items.is_empty():
		c["icon"] = UI.icon(defs, String(p.items[0]))
	return [c, {"text": "for %s" % String(p.season)}]


## 0.66.1: the things a store keeps for itself (a craft's store, a cellar's food), [] for one that
## takes anything: its `keeps` list, else the items of its only-tags, in the data's order.
func _keeps_items(store) -> Array:
	var k: Dictionary = Places.keeps(defs, String(store.type))
	var tags: Array = Places.only_tags(defs, store)
	var out := []
	for id in defs.listed("items"):
		if k.has(id) or (not tags.is_empty() and defs.get_def("items", id).get("tags", []).any(func(t): return t in tags)):
			out.append(id)
	return out


## 0.66.1: the place whose stores the Storage tab lists from beside `store` ("" for none: not a
## store of a place, someone else's, or the only one there).
func _kept_place(store) -> String:
	if store == null or Commands.is_loose(defs, store) or Theft.owner(world, defs, store, world.pc_entity()) != "":
		return ""
	var place := String(world.map.place_at(Vector2i(store.pos[0], store.pos[1])).get("id", ""))
	if place == "" or Places.stores(world, defs, Places.area(world, place)).size() < 2:
		return ""
	return place


## How many stores the place has (so the sheet can say the figure is all of them).
func _store_count(store) -> int:
	var place := String(world.map.place_at(Vector2i(store.pos[0], store.pos[1])).get("id", ""))
	return Places.stores(world, defs, Places.area(world, place)).size() if place != "" else 1


func _eaters(store) -> int:
	var place := String(world.map.place_at(Vector2i(store.pos[0], store.pos[1])).get("id", ""))
	return Raids.members(world, place).filter(func(m): return m.alive).size() if place != "" else 0


func _household_words(store) -> String:
	var n := _eaters(store)
	return "one person" if n <= 1 else "the %d who live here" % n


static func _days_words(days: float) -> String:
	if days < 1.0:
		return "less than a day"
	return "%d day%s" % [int(days), "" if int(days) == 1 else "s"]


## 0.94 (the designer: with no food at all the stores said "less than a day"): a food figure's
## chip, "none" when there is no food at all.
static func _food_days_words(days: float) -> String:
	return "none" if days <= 0.0 else _days_words(days)


# --- what things are, and how they're made (0.27, playtest: "how do I make a spear? Do I need
# a building or just poles? How do I harden a spear?") -------------------------------------

## Where a process is done, in words: "at a lit fire", "beside water, spring to autumn".
func _where_words(d: Dictionary) -> String:
	var req: Dictionary = d.get("requires", {})
	var bits := PackedStringArray()
	if req.has("station"):
		bits.append({"fire": "at a lit fire", "drying": "at a drying rack", "forge": "at a lit forge", "field": "at a field", "pen": "at a pen"}.get(String(req.station), "at a %s" % String(req.station)))
	if req.has("terrain_tag"):
		bits.append({"water": "beside water", "forest": "in the woods", "meadow": "on a meadow", "berries": "by a berry thicket", "reeds": "by reeds", "rock": "by rock", "ore": "on an ore outcrop", "dig": "on open ground or rock"}.get(String(req.terrain_tag), "by %s" % String(req.terrain_tag)))
	if d.has("animal_work"):
		bits.append(("beside a %s nobody keeps" if String(d.animal_work.work) == "tame" else "beside your %s") % String(defs.get_def("animals", String(d.animal_work.animal)).get("label", "animal")).to_lower())
	if d.get("sings_tree", false):   # 0.95: a sung work, beside the tree it takes (systems/oaksong.gd)
		bits.append("beside a living tree")
	if d.has("wakes_lantern"):   # 0.98 (oak_lantern): the waking song
		bits.append("beside a glow-lantern")
	if bits.is_empty():
		bits.append("anywhere, by hand")
	if req.has("season"):
		bits.append("in %s" % Work.list_words(req.season))
	if bool(req.get("taught", false)) and String(d.get("skill", "")) != "":  # (a flag: the process's own skill must have been taught)
		bits.append("once you've been taught %s" % String(defs.get_def("skills", String(d.skill)).label).to_lower())
	return ", ".join(bits)


func _stack_list(stacks: Array) -> String:
	var out := []
	for st in stacks:
		out.append(defs.count_words(String(st.item), int(st.qty)))
	return Work.list_words(out)


## A recipe in one line: "1 pole · at a lit fire · 45 min · crafting".
func _recipe_line(d: Dictionary) -> String:
	var bits := PackedStringArray()
	bits.append(_stack_list(d.inputs) if not d.inputs.is_empty() else ("nothing but the tree" if d.get("sings_tree", false) else "nothing but time"))   # (0.95: a sung work's wood is the tree's)
	bits.append(_where_words(d))
	bits.append(_duration(int(d.labour_minutes)))
	if String(d.get("skill", "")) != "":
		bits.append(String(defs.get_def("skills", String(d.skill)).label).to_lower())
	return " · ".join(bits)


## Everything worth knowing about an item: what it is (its notes), then what it does as each
## thing it can be (food, a weapon, armour, clothing, a tool), then how it's made and what
## it's for. 0.43 (playtest: "tap items in my inventory and get a popup with a description"):
## the card a pack, store or recipe row opens; the almanac's item page is the same words.
func _item_words(item: String, q := 0, en: Dictionary = {}) -> String:
	var d: Dictionary = defs.get_def("items", item)
	var lines := PackedStringArray()
	if not en.is_empty():   # 0.64: what the enchantment on it does, and how long it has
		lines.append(Enchant.card_words(world, defs, en))
	if String(d.get("notes", "")) != "":
		lines.append(PlainNotes.of(String(d.notes)))
	if Quality.gives(defs, item, q) != "":  # 0.30: what a grade gives it
		lines.append(Quality.gives(defs, item, q))
	var props: Dictionary = d.get("properties", {})
	var food := PackedStringArray()
	if float(props.get("nutrition", 0.0)) > 0.0:
		food.append(("nourishes %s once cooked or dried: not eaten raw" if bool(d.get("must_cook", false)) else "nourishes %s") % _num(float(props.nutrition)))   # 0.57
	if float(props.get("hydration", 0.0)) > 0.0:
		food.append("slakes thirst %s" % _num(float(props.hydration)))
	if not food.is_empty():
		food.append(("keeps about %s" % _days_words(float(d.spoilage.fresh_for_hours) / 24.0)) if d.has("spoilage") else "keeps")
		lines.append("As %s: %s." % ["food" if float(props.get("nutrition", 0.0)) > 0.0 else "drink", Words.and_list(food)])
	elif d.has("spoilage"):
		lines.append("Keeps about %s." % _days_words(float(d.spoilage.fresh_for_hours) / 24.0))
	if d.has("weapon"):
		lines.append("As a weapon: %s." % Arms.words(d.weapon))   # 0.42: damage, reach, hands, traits
	var against := String(GearWords.of(defs, world.pc_entity(), item).vs)   # 0.61: against what you wear or hold now
	for mark in ["+ ", "− "]:
		against = against.trim_prefix(mark)
	if against != "":
		lines.append("Against what you have now: %s." % against)
	if d.has("caster"):   # 0.58: a staff or an idol (systems/casting.gd)
		lines.append("As a focus: %s." % Casting.words(defs, item, q))
	if int(d.get("block", 0)) > 0:
		lines.append("As a shield: armour %d while a hand is free for it (not with a bow, a staff, or any two-handed weapon)." % int(d.block))
	if int(d.get("armour", 0)) > 0:
		lines.append("As armour: %d worn%s (armour adds up by slot and shield, %d at most)." % [int(d.armour), (" on the " + String(d.slot)) if String(d.get("slot", "")) != "" else "", Arms.ARMOUR_MAX])
	if float(d.get("encumbrance", 0.0)) > 0.0:   # 0.66: armour slows you (Movement.burden)
		lines.append("Weighs on you: %s%% off your pace %s, less for the strong and more for the weak." % [str(snappedf(100.0 * float(d.encumbrance), 0.1)).trim_suffix(".0"),
				"while it is on your arm" if int(d.get("block", 0)) > 0 else "while you wear it"])
	var warm := float(props.get("insulation", 0.0))
	if warm > 0.0 or float(props.get("weatherproofing", 0.0)) > 0.0:
		var wear := PackedStringArray()
		if warm > 0.0:
			var per := _degrees_per_insulation()
			wear.append("warmth +%s (%s°C)%s" % [_num(warm), _num(warm * per), (" worn " + {"body": "on the body", "cloak": "over the shoulders, one cloak at a time", "head": "on the head", "feet": "on the feet", "hands": "on the hands"}.get(String(d.get("slot", "")), "")) if String(d.get("slot", "")) != "" else ""])
		if float(props.get("weatherproofing", 0.0)) > 0.0:
			wear.append("keeps the rain off")
		lines.append("As clothing: %s." % ", ".join(wear))
	if float(props.get("fuel", 0.0)) > 0.0:
		lines.append("As fuel: burns %s." % _duration(int(float(props.fuel) * 60.0)))
	if d.has("light"):
		var lt: Dictionary = d.light
		lines.append("As a light: %d tiles for %s%s." % [int(lt.get("radius", 0)), _duration(int(float(lt.get("hours", 0.0)) * 60.0)),
				(", on a %s" % String(defs.get_def("items", String(lt.fuel)).get("label", "fuel")).to_lower()) if lt.has("fuel") else (", then it's spent" if bool(lt.get("consumed", false)) else "")])
	if float(d.get("carry_mult", 1.0)) > 1.0:
		lines.append(("As a cart: you carry %s times as much with it; a full one halves your pace." if float(d.get("load_slows", 1.0)) >= 0.5 else "On your back: you carry %s times as much with it; a full one slows you only a little.") % _num(float(d.carry_mult)))   # 1.2: the sumpter pack
	var jobs := PackedStringArray()   # 0.43: what it opens up as a tool (processes that need it in the pack)
	var quicker := PackedStringArray()   # 0.54.2: and what goes quicker with it held
	var more := PackedStringArray()   # 1.1: and what brings in more with it held (a net's fish)
	for pid in defs.listed("processes"):
		var p: Dictionary = defs.get_def("processes", pid)
		var aid: Dictionary = p.get("aided_by", {})
		if String(aid.get("item", "")) == item and float(aid.get("yield_mult", 1.0)) > 1.0:
			more.append(String(p.label).to_lower())
		var need: Dictionary = Tools.needed(defs, p)
		if need.has(item):
			jobs.append("%s (%s%s)" % [String(p.label).to_lower(), _where_words(p), (", at %d%% of the pace" % roundi(100.0 / float(need[item]))) if float(need[item]) > 1.0 else ""])
		elif float(Tools.helping(defs, p).get(item, 1.0)) < 1.0:
			quicker.append("%s (%d%% of the time)" % [String(p.label).to_lower(), roundi(100.0 * float(Tools.helping(defs, p)[item]))])
	if not jobs.is_empty():
		lines.append("As a tool: with it you can %s." % Work.list_words(Array(jobs)))
	if not quicker.is_empty():
		lines.append("Held, it makes quicker work of %s." % Work.list_words(Array(quicker)))
	if not more.is_empty():
		lines.append("Held, it brings in more from each round of %s." % Work.list_words(Array(more)))
	if Tools.takes_slot(defs, item):
		lines.append("One tool is held at a time: starting work takes up the best you carry for it.")
	if String(d.get("teaches_plan", "")) != "":
		lines.append("Reading it teaches how a %s is built." % String(defs.get_def("structures", String(d.teaches_plan)).get("label", "building")).to_lower())
	if d.has("remedy"):   # 0.46
		lines.append("As a remedy. %s" % _remedy_words(item, q))
	if Unmake.can_be(defs, item):   # 0.46: taking it apart
		var upc := world.pc_entity()
		var ust := Unmake.station_of(defs, item)
		lines.append("Take apart: %s%s%s" % [_take_apart_words(upc, item),
				(" Beside a lit %s." % Work._station_words(defs, ust)) if ust != "" else "",
				(" Only someone taught %s." % String(defs.get_def("skills", Unmake.skill_of(defs, item)).label).to_lower()) if defs.get_def("skills", Unmake.skill_of(defs, item)).get("taught_gated", false) else ""])
	var found_in := PackedStringArray()   # 0.46: a find that comes with a round of something
	for pid in defs.listed("processes"):
		for f in defs.get_def("processes", pid).get("finds", []):
			if String(f.item) == item:
				found_in.append("%s (%s; only at some spots, about %d%% of them)" % [String(defs.get_def("processes", pid).label).to_lower(),
						Work.list_words(f.get("season", ["any season"])), roundi(float(f.share) * 100.0)])
	if not found_in.is_empty():
		lines.append("Found now and then while you %s." % Words.or_list(found_in))
	lines.append("Weighs %s kg each." % _num(float(d.get("weight", 0.0))))
	var made := PackedStringArray()
	var used := PackedStringArray()
	var me := world.pc_entity()
	for pid in defs.listed("processes"):
		var p: Dictionary = defs.get_def("processes", pid)
		if me != null and not _knows_lore(me, pid):
			continue   # 0.46: the poisoner's craft is shown only to those who know it
		if p.outputs.any(func(o): return o.item == item):
			made.append("%s: %s" % [p.label, _recipe_line(p)])
		if p.inputs.any(func(i): return i.item == item):
			used.append(String(p.label).to_lower())
	for cid in defs.listed("crops"):
		var c: Dictionary = defs.get_def("crops", cid)
		if c.get("yields", []).any(func(y): return y.item == item):
			made.append("Harvested from %s" % String(c.label).to_lower())
		if String(c.get("seed", "")) == item:
			used.append("sowing %s" % String(c.label).to_lower())
	for sid in defs.listed("structures"):
		var sd: Dictionary = defs.get_def("structures", sid)
		if sd.get("build", {}).get("inputs", []).any(func(i): return i.item == item):
			used.append("building a %s" % String(sd.label).to_lower())
	if not made.is_empty():
		lines.append("Made by:\n  " + "\n  ".join(made))
	if not used.is_empty():
		lines.append("Used for: " + Words.and_list(used) + ".")
	return "\n".join(lines)


## How many °C a point of warmth (insulation) is worth: the exposure need's own figure.
func _degrees_per_insulation() -> float:
	for id in defs.ids("needs"):
		var c: Dictionary = defs.get_def("needs", id).change
		if String(c.get("driver", "")) == "exposure":
			return float(c.get("degrees_per_insulation", 1.0))
	return 1.0


## 0.68: a pack or store row's card: a written plan's own (`plan` its key), else the thing's.
func _stack_card(item: String, q: int, en: Dictionary, plan: String) -> void:
	if plan != "":
		_plan_card(plan)
	else:
		_item_card(item, q, en)


## 0.68: a stack's picture: a written plan of a building shows that building's drawing on the
## parchment (the old writings' pictures), any other plan the plain one.
func _stack_icon(st: Dictionary) -> Texture2D:
	return _plan_icon(Inventory.plan_of(st)) if Calligraphy.is_writing(String(st.get("item", ""))) else UI.icon(defs, String(st.get("item", "")))


static var _plan_icons := {}

func _plan_icon(key: String) -> Texture2D:
	if Calligraphy.kind_of(key) == "structure":
		var path := "res://art/icons/FH_written_plan_%s.png" % Calligraphy.id_of(key)
		if not _plan_icons.has(path):
			_plan_icons[path] = load(path) if ResourceLoader.exists(path) else null
		if _plan_icons[path] != null:
			return _plan_icons[path]
	return UI.icon(defs, Calligraphy.item_for(key))   # (0.69.1: a spell's scroll)


## 0.68 (systems/calligraphy.gd): a written plan's card: what it teaches, whether you know it,
## its worth, and that reading it uses it up.
func _plan_card(key: String) -> void:
	var pc := world.pc_entity()
	var lines := PackedStringArray()
	if Calligraphy.kind_of(key) == Calligraphy.MAP_KIND:   # 0.76: a map
		var f: Array = Maps.fresh(world, defs, pc, key)
		var cs: Array = Maps.parse(key).get("caches", [])
		lines.append("A map of %s: %d squares of land, %d you haven't seen%s." % [Maps.words(key), Maps.squares(key), int(f[0]),
				(", and %s" % ("a hidden cache marked" if cs.size() == 1 else "%d hidden caches marked" % cs.size())) if not cs.is_empty() else ""])
		lines.append("It shows you nothing new: worth selling on." if Calligraphy.knows(world, defs, pc, key) else "Read it and that land is on your map. Reading uses it up.")
		lines.append("Worth about %d coin to a trader." % maxi(1, roundi(Maps.worth(defs, key) / Trade.coin_worth(world, defs))))
		sheet.describe(Calligraphy.label(defs, key), "\n".join(lines), _plan_icon(key))
		return
	if Calligraphy.kind_of(key) == Calligraphy.SPELL:   # 0.69.1: a spell scroll
		var sp := Calligraphy.id_of(key)
		lines.append("The spell %s, written out%s. Its price, learned: %s." % [Calligraphy.thing_words(defs, key),
				(" (magic %d)" % Magic.min_magic(defs, sp)) if Magic.min_magic(defs, sp) > 0 else "", Magic.learn_words(defs, sp)])
		var rw: String = Calligraphy.read_refusal(defs, pc, key)
		lines.append("You know it already: worth selling on." if Calligraphy.knows(world, defs, pc, key) else ("Read it and it's yours. Reading uses it up." if rw == "" else rw))
		lines.append("Worth about %d coin to a mage who doesn't know it." % maxi(1, roundi(Calligraphy.value_to(world, defs, null, key) * Calligraphy.UNKNOWN_MULT / Trade.coin_worth(world, defs))))
		sheet.describe(Calligraphy.label(defs, key), "\n".join(lines), _plan_icon(key))
		return
	var what := Calligraphy.thing_words(defs, key)
	var sk := Calligraphy.skill_of(defs, key)
	var lv := int(Calligraphy.difficulty(defs, key))
	lines.append("How to %s a %s%s." % ["build" if Calligraphy.kind_of(key) == "structure" else "make", what,
			(" (%s %d)" % [String(defs.get_def("skills", sk).get("label", sk)).to_lower(), lv]) if sk != "" and lv > 0 else ""])
	lines.append("You know it already: worth selling on." if Calligraphy.knows(world, defs, pc, key) else "Read it and it's yours. Reading uses it up.")
	lines.append("Worth about %d coin to someone who doesn't know it." % maxi(1, roundi(Calligraphy.value_to(world, defs, null, key) * Calligraphy.UNKNOWN_MULT / Trade.coin_worth(world, defs))))
	lines.append("Weighs %s kg." % _num(float(defs.get_def("items", Calligraphy.ITEM).get("weight", 0.0))))
	if Unmake.is_writing(defs, Calligraphy.ITEM):   # 0.72
		lines.append("Taken apart: %s" % _unmake_writing_words(Calligraphy.ITEM))
	sheet.describe(Calligraphy.label(defs, key), "\n".join(lines), _plan_icon(key))


## The card a thing's row opens (0.43): its name, its picture and _item_words.
func _item_card(item: String, q := 0, en: Dictionary = {}) -> void:
	sheet.describe(_cap(Quality.words(defs, item, q)) + _en_mark({"en": en} if not en.is_empty() else {}), _item_words(item, q, en), UI.icon(defs, item))


## What the almanac says about a thing (0.28): all from the data, so a new animal, crop or
## building explains itself.
func _almanac_words(key: String) -> String:
	var kind := key.get_slice(":", 0)
	var id := key.get_slice(":", 1)
	var lines := PackedStringArray()
	match kind:
		"item":
			return _item_words(id)
		"animal":
			var d: Dictionary = defs.get_def("animals", id)
			var kept: bool = d.has("livestock")
			lines.append("%s %s" % ["Kept at a pen for what it gives." if kept else "Wild.", "It attacks people when hungry." if bool(d.get("hostile", false)) else ("It runs, but charges whoever hurts it (an arrow from afar too) and gores whoever brings it to bay." if bool(d.get("charges_when_hurt", false)) else "It runs, but turns and gores whoever brings it to bay." if bool(d.get("at_bay", false)) else "It runs rather than fights.")])
			if kept:
				var lv: Dictionary = d.livestock
				var feed := PackedStringArray()
				for pid in defs.listed("processes"):
					var p: Dictionary = defs.get_def("processes", pid)
					if p.has("animal_work") and String(p.animal_work.animal) == id and String(p.animal_work.work) == "feed":
						feed.append(_stack_list(p.inputs))
				if bool(lv.get("self_feeds", false)):   # 0.64: the cat grazes nothing ("it grazes for itself in ."): it takes its own from the stores
					lines.append("Eats: %s only, one at a time, taken from the stores at home by itself when it's hungry (what keeps least first). With none there it comes to you hungry; unfed for %d days it starves." % [
							Livestock.food_words(defs, id), int(lv.get("starves_after_days", 0))])
				else:
					lines.append("Eats: it grazes for itself in %s. The rest of the year it eats %s a time from the stores at home, by itself when it's hungry; with none there for %d days it starves." % [
							Work.list_words(lv.get("grazes", [])), Words.or_list(feed) if not feed.is_empty() else "what it can find", int(lv.get("starves_after_days", 0))])
				if lv.has("product"):
					if bool(lv.product.get("yearly", false)):   # 0.54: a fleece, shorn in its season
						lines.append("Gives: %s once a year, shorn beside it in %s; it grows back by the next." % [defs.count_words(String(lv.product.item), int(lv.product.qty)), Livestock._yield_seasons(defs, id)])
					else:
						lines.append("Gives: %s a day, taken beside it." % defs.count_words(String(lv.product.item), int(lv.product.qty)))
				if lv.has("forages"):   # 0.70: a pig, near the woods
					lines.append("It forages only within %d tiles of woods; anywhere else it eats from the stores all year." % int(lv.forages.within))
				if bool(lv.get("eats_scraps", false)):
					lines.append("Eats what goes off in the stores at home, by itself, so nothing rots to waste.")
				if lv.has("breeds"):
					var lit: Array = lv.breeds.get("litter", [])
					lines.append("Breeds in %s, up to a herd of %d%s." % [Work.list_words(lv.breeds.get("seasons", [])), int(lv.breeds.get("max_herd", 0)),
							(", in litters of %d to %d" % [int(lit[0]), int(lit[1])]) if lit.size() >= 2 else ""])
				if lv.has("cull"):
					lines.append("Villagers keep %d to breed from and kill the rest in %s." % [int(lv.cull.keep), Work.list_words(lv.cull.seasons)])
				lines.append("A village that keeps more than one may part with one, bartered for on the trade sheet: worth about %d coin, more to a hungry place." % roundi(Trade.base_worth(defs, Trade.ANIMAL + id) / Trade.coin_worth(world, defs)))   # 0.50.3
				if lv.has("feral"):   # 0.48
					lines.append("Some have gone wild: small herds live out %s, far from any village, nobody's. Carry what it eats and one comes to you; tame it and it follows you home." % {"meadow": "on the far meadows", "forest": "at the edges of the far woods"}.get(String(lv.feral.terrain_tag), "on the land"))
			if Pets.is_pet_kind(defs, id):   # 0.72 (sim/systems/pets.gd)
				lines.append("A pet: kept as yours, when it's hungry it comes to you and goes round your feet until it's fed; starving, it %s." % String(Pets.spec(defs, id).get("call", Pets.CALL)))
			if d.has("spawn"):
				lines.append("Found: %s, in %s." % [{"forest": "in the woods", "meadow": "on the meadows"}.get(String(d.spawn.get("terrain_tag", "")), "about"), Work.list_words(d.spawn.get("seasons", []))])
			var pack: Array = d.get("pack", [1, 1])
			if int(pack[1]) > 1:
				lines.append("Goes about in %s." % ("ones and twos" if int(pack[1]) == 2 else "packs of up to %d" % int(pack[1])))
			lines.append("Body: %d HP, bites or butts for %s." % [int(d.get("hp", 1)), String(d.get("damage", "d4"))])
			if not d.get("drops", []).is_empty():
				lines.append("Killed, it leaves %s." % _stack_list(d.drops))
		"structure":
			var d: Dictionary = defs.get_def("structures", id)
			var what := Buildings.purpose(defs, id)   # 0.57 (playtest: the quarry works' page "still doesn't explain what the building does")
			if what != "":
				lines.append(what)
			if d.has("build"):
				var need := _inputs(d)
				lines.append("Built from %s: %s of work%s." % [Building.materials_words(defs, need) if not need.is_empty() else "nothing but effort",
						_duration(int(float(d.build.labour_hours) * 60.0)), (" (" + String(defs.get_def("skills", String(d.build.skill)).label).to_lower() + ")") if d.build.has("skill") else ""])
			elif bool(d.get("loose", false)):
				lines.append("Whatever is put down on the ground. It goes when it's picked up.")
			if d.has("wear"):   # 0.47 (systems/wear.gd)
				var ruin := String(d.wear.get("ruin", ""))
				lines.append("Wears out in about %d years untended, and %s. Mending it takes %s, with %s of work." % [int(d.wear.years),
						("falls to a %s" % String(defs.get_def("structures", ruin).label).to_lower()) if ruin != "" else "rots away to nothing",
						Wear.mend_words(defs, id), _duration(int(Wear.mend_hours(defs, id) * 60.0))])
			if bool(d.get("fallen", false)):
				lines.append("A ruin: it can't be mended or built back. Search it for what it kept; clearing it away takes %s or more, and gives nothing back." % _duration(int(float(d.get("demolish_hours", 0.0)) * 60.0)))
			if int(d.get("capacity", 0)) > 0:
				lines.append("Sleeps %d, under a roof." % int(d.capacity))
			if d.has("storage"):
				lines.append("A store: %d kinds of thing." % int(d.storage.get("slots", 0)))
			if d.has("burns"):
				lines.append("A fire: warms those near by %d°C, and burns %s of fuel an hour." % [int(d.burns.get("warmth_c", 0)), _num(float(d.burns.get("fuel_per_hour", 0.0)))])
			var done := PackedStringArray()
			for pid in defs.listed("processes"):
				var p: Dictionary = defs.get_def("processes", pid)
				if String(p.get("requires", {}).get("station", "")) in d.get("station_tags", []):
					done.append(String(p.label).to_lower())
			if not done.is_empty():
				lines.append("Here you can: %s." % Words.and_list(done))
			if "pen" in d.get("station_tags", []):
				lines.append("Animals kept at home stay in it, safe from wolves.")
		"terrain":
			var d: Dictionary = defs.get_def("terrain", id)
			lines.append("Can't be walked on." if not bool(d.get("walkable", true)) else ("Slow going (%s times as long to cross)." % _num(float(d.move_cost))) if float(d.get("move_cost", 1.0)) > 1.0 else "Easy walking.")
			if float(d.get("properties", {}).get("hydration", 0.0)) > 0.0:
				lines.append("You can drink here.")
			var here := PackedStringArray()
			for pid in defs.listed("processes"):
				var p: Dictionary = defs.get_def("processes", pid)
				var req: Dictionary = p.get("requires", {})
				if String(req.get("terrain_tag", "")) in d.get("tags", []):
					here.append("%s%s" % [String(p.label).to_lower(), (" (%s)" % Work.list_words(req.season)) if req.has("season") else ""])
			if not here.is_empty():
				lines.append("Beside it you can: %s." % Words.and_list(here))
			if "forest" in d.get("tags", []):
				lines.append("Wolves come out of the woods in autumn and winter.")
			var swc: Dictionary = Sward.cfg(defs)   # 0.68: fescue sown in pens
			if not swc.is_empty() and id in [String(swc.sown), String(swc.into)]:
				lines.append("Sown in a pen from %s in %s: hay ground after about %d growing days (winter's don't count)." % [
						String(defs.get_def("items", String(swc.seed)).label).to_lower(), Work.list_words(swc.sow_seasons), int(swc.days)])
				lines.append("In %s it spreads to the pen's open ground beside it, never past the hurdles. The herd grazes it without eating it bare; cutting hay leaves it bare a while." % Work.list_words(swc.seasons))
		"crop":
			var c: Dictionary = defs.get_def("crops", id)
			var sown := PackedStringArray()
			for pid in defs.listed("processes"):
				var p: Dictionary = defs.get_def("processes", pid)
				if String(p.get("plants", "")) == id:
					sown.append("%s, in %s" % [_stack_list(p.inputs), Work.list_words(p.get("requires", {}).get("season", []))])
			lines.append("Sown in a field from %s." % (Words.or_list(sown) if not sown.is_empty() else String(defs.get_def("items", String(c.seed)).label).to_lower()))
			lines.append("Ripe in about %d days if tended every %d; left untended it grows slowly and yields less." % [int(c.grow_days), int(c.needs_tending_every_days)])
			lines.append("A day colder than %d°C kills it." % int(c.get("frost_below_c", 0)))
			lines.append("Brings in %s." % _stack_list(c.get("yields", [])))
			if bool(c.get("paddy", false)):   # 0.70 (systems/soil.gd)
				lines.append("Grows only in a paddy: a field with water touching it.")
			if c.has("soil_draw"):
				var dr := int(c.soil_draw)
				var hu := float(c.get("soil_hunger", 0.0))
				lines.append("%s on the ground, more so sown where it grew last; on tired ground it gives %s." % [
						"Hard" if dr >= 90 else ("Easy" if dr <= 50 else "Middling"),
						"much less" if hu >= 0.8 else ("hardly less" if hu <= 0.3 else "less")])
		"spell":   # 0.31+: what a spell is (Help says how magic is learned and cast)
			var d: Dictionary = defs.get_def("spells", id)
			if String(d.get("kind", "")) == "art":
				lines.append("An art, not a spell: knowing it, a spell's price can be paid by someone else near you.")
			else:
				lines.append(_cap(Magic.effect_words(defs, id)))
				if d.has("cast_cost"):
					lines.append("Each casting: %s." % Magic.cost_words(defs, id))
			if bool(d.get("innate", false)):   # 0.58: Tend the land
				lines.append("Known to anyone who knows magic: nothing to learn, nothing lasting to pay.")
			else:
				if d.has("learn_cost"):
					lines.append("The price of knowing it: %s." % Magic.learn_words(defs, id))
				lines.append("Taught by someone who knows it%s." % (", or worked out alone at the price, win or lose" if bool(d.get("experiment", false)) else ""))
			if not d.get("requires_spells", []).is_empty():   # 0.42 (M): the tree
				lines.append("Builds on %s: know %s first." % [Magic.spell_labels(defs, d.requires_spells), "it" if d.requires_spells.size() == 1 else "them"])
			if not Magic.opens(defs, id).is_empty():
				lines.append("Knowing it opens the way to %s." % Magic.spell_labels(defs, Magic.opens(defs, id)))
			if Magic.sources_words(defs, id).contains("read at"):
				lines.append("Written at the %s." % Magic.sources_words(defs, id).get_slice("read at the ", 1))
			if String(d.get("notes", "")) != "":
				lines.append(PlainNotes.of(String(d.notes)))
		"people":
			var d: Dictionary = defs.get_def("peoples", id)
			for w in Peoples.words(defs, id):
				lines.append(_cap(String(w)) + ("" if String(w).ends_with(".") else "."))
			if String(d.get("notes", "")) != "":
				lines.append(PlainNotes.of(String(d.notes)))
		"injury":
			var d: Dictionary = defs.get_def("injuries", id)
			var fx := PackedStringArray()
			var e: Dictionary = d.get("effects", {})
			if e.has("capacity"):
				fx.append("works and walks at %d%%" % roundi(float(e.capacity) * 100.0))
			if e.has("walk"):
				fx.append("walks at %d%%" % roundi(float(e.walk) * 100.0))
			if e.has("ranged"):
				fx.append("shoots at %d%%" % roundi(float(e.ranged) * 100.0))
			for a in e.get("attribute", {}):
				fx.append("%s %d" % [a, int(e.attribute[a])])
			lines.append("Left by a blow that goes deep: %s." % (Words.and_list(fx) if not fx.is_empty() else "a mark, nothing more"))
			var window: float = float(d.get("treat_within_hours", 0.0))
			lines.append(("Treated within %d hours (medicine, mend), it passes; too late, it has set, and only Knit can mend it." % int(window)) if window > 0.0 else "Nothing can be done for it but Knit.")
			if float(d.get("heals_after_days", 0.0)) > 0.0:
				lines.append("Heals by itself after %d days." % int(d.heals_after_days))
		"disease":
			var d: Dictionary = defs.get_def("diseases", id)
			if String(d.get("notes", "")) != "":
				lines.append(PlainNotes.of(String(d.notes)))
			var stages := PackedStringArray()
			for st in d.get("stages", []):
				stages.append(String(st.get("label", st.get("id", ""))).to_lower())
			if not stages.is_empty():
				lines.append("It runs: %s." % Words.and_list(stages, "then"))
			var cures: PackedStringArray = Disease.treatment_lines(defs, id)   # 0.96: how to treat it, from the data
			if not cures.is_empty():
				lines.append("How to treat it:")
				for c in cures:
					lines.append("· " + c)
	return "\n".join(lines)


## The almanac's screen, on a thing if one is named.
## The chore board on a household's hut (0.38 playtest; view/chores.gd): what wants doing
## and when, and who did it last.
## 0.40: a building's sheet (systems/buildings.gd): its state, what it is for, and the
## household's chore board from there.
func _open_building(s: Dictionary) -> void:
	if _sleeping:
		return
	_stop_time()
	var d: Dictionary = defs.get_def("structures", String(s.type))
	var god := String(s.get("god", "")) if int(d.get("god_shrine", 0)) > 0 else ""
	sheet.open(_cap(Gods.shrine_words(defs, s)) if god != "" else String(d.label))
	if god != "":
		_god_header(god)
	if d.has("grows"):   # 0.54: a young tree or bush: how long it has, and the first winter's frost
		sheet.note(_cap(Saplings.words(world, defs, s)), Palette.TEXT, Pictures.of(defs, "structure:" + String(s.type)))
	elif Snares.is_trap(s):   # 0.96: what it holds, and whose (1.1: a fish trap too)
		sheet.note(_cap(Snares.words(world, defs, s, EventText._place(world, String(s.get("owner", ""))) if String(s.get("owner", "")) != "" else "")) + ".", Palette.TEXT, TileArt.trap(String(s.type), Snares.state(s)))
	else:
		sheet.note(Buildings.state_words(world, defs, s), Palette.TEXT, Pictures.of(defs, "structure:" + String(s.type)))
	var purpose := Buildings.purpose(defs, String(s.type))
	if purpose != "" and not Livestock.is_pen(defs, s):   # (0.57: a pen's own words say its room, and what's in it)
		sheet.note(purpose, Palette.MUTED)
	if Livestock.is_pen(defs, s):   # 0.57 (playtest: "clicking a pen should show info about over-capacity")
		var pw := Pens.words(world, defs, s)
		sheet.note(pw, Palette.DANGER if "Over its room" in pw else Palette.TEXT)
	_door_note(s)   # 0.49
	_fire_rows(s, func(): _open_building(s))   # 0.77: alight, fought, set alight, raised again
	_study_row(s)   # 0.53
	_wear_rows(s, func(): _open_building(s))   # 0.47: how it stands, and mending it (or clearing the ruin)
	_hosting_rows(s, func(): _open_building(s))   # 0.45
	_upgrade_rows(s, func(): _open_building(s))   # 0.46
	if s.has("storage") and not s.storage.is_empty():
		var slots := int(d.get("storage", {}).get("slots", 0))
		sheet.heading("In it · %d of %d kinds" % [s.storage.size(), slots] if slots > 0 and Places.is_store(defs, s) else "In it")   # 0.57: how full it is
		if Places.is_store(defs, s):
			_fill_bar_row(s)   # 0.58: and the bar
		for st in _sorted_stacks(s.storage):
			sheet.note(_stack_words(st), Palette.TEXT, Pictures.of(defs, "item:" + String(st.item)))
	var pl := String(world.map.place_at(Vector2i(s.pos[0], s.pos[1])).get("id", ""))
	if pl != "":
		sheet.nav("Chores here", "The household's board", true, func(): _open_chores(pl))
	sheet.fit()


## 0.83.3 (the designer: "Shrines - make it obvious who the shrine is to. Add the god name and icon
## somewhere prominent when you open the sheet"): the top of a shrine's sheet: the god's sign, big, its
## name and what it is god of, and whether it is yours. Meta "god_header" (the god's id) for the checks.
const GOD_SIGN_PX := 68
const GodArt := preload("res://view/god_art.gd")


## 0.84.1 (the designer: "definitely b"): a Follow row wears the god's card (view/god_art.gd) at
## twice its pixels, wider than a row's usual icon.
func _god_card_on(b: Button, god: String) -> void:
	var tex: Texture2D = GodArt.card2(god)
	if b == null or tex == null:
		return
	b.set_meta("god_card", god)
	b.icon = tex
	b.expand_icon = false
	b.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	b.add_theme_constant_override("icon_max_width", int(tex.get_width()))
	b.add_theme_constant_override("h_separation", 12)
	b.custom_minimum_size.y = maxf(b.custom_minimum_size.y, tex.get_height() + 10.0)
	for face in b.get_children():   # the words inside (Sheet.inside) start past the card, not a row icon's width
		if face is VBoxContainer:
			face.offset_left = 10 + tex.get_width() + 10

func _god_header(god: String) -> void:
	var gd: Dictionary = Gods.god(defs, god)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	row.set_meta("god_header", god)
	row.mouse_filter = Control.MOUSE_FILTER_PASS
	var tex: Texture2D = GodArt.card2(god)   # 0.84.1: the god's card (view/god_art.gd), at twice its pixels
	if tex == null:
		tex = Pictures.stat("god_" + god)
	if tex != null:
		var pic := TextureRect.new()
		pic.texture = tex
		pic.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		pic.stretch_mode = TextureRect.STRETCH_KEEP_CENTERED
		pic.custom_minimum_size = tex.get_size()
		pic.mouse_filter = Control.MOUSE_FILTER_IGNORE
		pic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		row.add_child(pic)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 0)
	col.alignment = BoxContainer.ALIGNMENT_CENTER
	col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var name_l := UI.label(String(gd.get("label", Gods.label(defs, god))), 24, Palette.TEXT)
	name_l.add_theme_font_override("font", UI.font(700))
	name_l.set_meta("god_name", true)
	col.add_child(name_l)
	if gd.has("of"):
		col.add_child(UI.label("God of %s" % String(gd.of), 15, Palette.TEXT))
	var pc := world.pc_entity()
	var mine: bool = Gods.of(pc) == god
	col.add_child(UI.label("Your god · favour %d" % Gods.favour(pc) if mine else ("You follow %s." % Gods.name_of(defs, Gods.of(pc)) if Gods.of(pc) != "" else "You follow no god."), 13, Palette.GOOD if mine else Palette.MUTED))
	row.add_child(col)
	sheet.add(row)


## 0.53 (playtest: "when I click on the Brackenford well I can't learn how to make wells"): a
## building whose plan the player lacks says so on its own sheet, with Study (or why not yet:
## the skill it wants, or standing beside it). It was only in Do → Build, beside it.
func _study_row(s: Dictionary) -> void:
	var Plans = Lazy.l("res://sim/systems/plans.gd")
	var pc := world.pc_entity()
	if Plans.needs_plan(defs, String(s.type)) and not Plans.knows(pc, String(s.type)):
		_study_action(s, String(s.type), func(): _open_building(s))
	for pl in Plans.site_plans(defs, String(s.type)):   # 0.54.2: a ruin's plans, worked out from what's left
		if Plans.needs_plan(defs, pl) and not Plans.knows(pc, pl):
			_study_action(s, pl, func(): _open_building(s))


## 0.54.2: one Study row: a standing building's own plan, or a plan worked out from a ruin's
## remains (construction 50, Plans.RUIN_STUDY_LEVEL), with why not when it can't be done yet.
func _study_action(s: Dictionary, plan: String, back: Callable) -> void:
	var Plans = Lazy.l("res://sim/systems/plans.gd")
	var pc := world.pc_entity()
	var pd: Dictionary = defs.get_def("structures", plan)
	var ruin: bool = plan != String(s.type)
	var why: String = Plans.study_refusal(world, defs, pc, s, plan)
	var sid: int = int(s.id)
	var hours: float = Plans.RUIN_STUDY_HOURS if ruin else float(pd.build.get("study_hours", 4.0))
	sheet.next_icon = Pictures.of(defs, "structure:" + plan)
	var label := ("Work out a %s from the ruin" if ruin else "Study the %s") % String(pd.label).to_lower()
	var how := "Pore over what's left of it until you know how a %s was built: then you can plan one yourself." % String(pd.label).to_lower() if ruin \
			else "Look it over until you know how it's built: then you can plan one yourself (or learn it from someone who knows it, or a written plan)."
	sheet.action("%s · %s" % [label, _duration(int(hours * 60))], ("%s %s" % [why, how]).strip_edges(), why == "", func():
		if _command({"type": "study", "structure": sid, "plan": plan}):
			sheet.close()
			_begin()
		else:
			back.call())


## 0.50 (systems/strain.gd): how worn a place's land is by casting, when the player can tell
## (they read the land, or cast and feel it, or it shows in the crops); nothing otherwise.
func _land_note(place_id: String) -> void:
	var hw: String = Lazy.l("res://sim/systems/hollow.gd").land_words(world, defs, place_id)   # 0.86: the land gone grey (anyone can see it)
	if hw != "":
		sheet.note(hw, Palette.MUTED)
	var words := Strain.reading_words(world, defs, world.pc_entity(), place_id)
	if words == "":
		return
	var sev: float = Strain.severity(world, defs, place_id)
	sheet.note(words, Palette.DANGER if sev >= 0.5 else (Palette.HEARTH if sev > 0.0 else Palette.MUTED))


## 0.54 (sim/systems/bent.gd; playtest: "Themed villages based on the personality of the person
## running it"): the village's ways on its chore board, a line and why ("Orrin, who heads it, is
## bold and ambitious..."), how you fit them if you live there, and for its head "Say what
## <village> is about".
## 0.59 (sim/systems/repute.gd): what a village you don't live in has heard of you, in words.
func _repute_note(place_id: String) -> void:
	var pc = world.pc_entity()
	if Places.home_id(world, pc) == place_id:
		return
	var heard: Array = ReputeText.place_lines(world, defs, place_id, pc)
	if heard.is_empty():
		return
	sheet.heading("What they've heard of you")
	for r in heard.slice(0, 5):
		sheet.note(String(r[0]), Palette.GOOD if bool(r[1]) else Palette.HEARTH)


func _ways_note(place_id: String) -> void:
	var faith: String = Gods.place_words(world, defs, place_id)   # 0.81: who follows whom there, and their shrines
	if faith != "":
		sheet.note(faith, Palette.MUTED)
	var line: String = Bent.words(world, defs, place_id)
	if line == "":
		return
	var hostile: bool = Bent.hostility(world, defs, place_id) > 0.0
	sheet.note("Its ways · " + line, Palette.DANGER if hostile and not world.pc_entity().spells.is_empty() else Palette.TEXT)
	var why: String = Bent.why_words(world, defs, place_id)
	if why != "":
		sheet.note(why, Palette.MUTED)
	if hostile:
		sheet.note("They have no time for magic here: a caster seen casting is thought much less of, told to go, and driven out if they stay.", Palette.HEARTH)
	var prayer: String = Worship.place_words(world, defs, place_id)   # 0.60: the day of prayer
	if prayer != "":
		sheet.note(prayer, Palette.MUTED)
	var pc = world.pc_entity()
	if Places.home_id(world, pc) == place_id:
		var fw: String = Bent.fit_words(world, defs, pc)
		if fw != "":
			sheet.note(fw + (" You feel at home among them." if Bent.fit_home(pc) > 0.0 else " It weighs on you: you feel you don't belong."), Palette.GOOD if Bent.fit_home(pc) > 0.0 else Palette.HEARTH)
	var said: Array = Bent.said_lines(world, defs, place_id)   # 0.54: grumbles and contentments, in their own words
	if not said.is_empty():
		sheet.heading("What folk say")
		for r in said:
			sheet.note(String(r[1]), Palette.HEARTH if String(r[0]) == "g" else Palette.GOOD)
	if Bent.declare_refusal(world, defs, pc, "") == "" and Places.home_id(world, pc) == place_id:
		sheet.nav("Say what %s is about" % _cap(Villages.name_of(world, place_id)), "You head it: say what it lives for, and it turns that way, as a head's nature turns a village. Its people's own leanings still pull.", true, func(): _open_declare(place_id))
	_covenant_rows(place_id)


## 0.84 (sim/systems/covenant.gd): the covenant a village keeps, in plain words; for its head, a row to
## set it; for one who lives there, a row to leave (a second tap says what that means).
func _covenant_rows(place_id: String) -> void:
	var pc = world.pc_entity()
	var cw: String = Covenant.words(world, place_id)
	if cw != "":
		var by = Covenant.set_by(world, place_id)
		sheet.note("Its covenant · %s%s" % [cw, (" Kept since %s said so." % by.name) if by != null and by.alive and by != pc else ""], Palette.HEARTH)
	if Places.home_id(world, pc) != place_id:
		return
	var nm := _cap(Villages.name_of(world, place_id))
	if Covenant.set_refusal(world, defs, pc, "") == "":
		sheet.nav("Set what %s keeps" % nm, "You head it: one covenant its people keep. Whoever breaks it where they're seen is thought less of, and one who keeps breaking it is told to go.", true, func(): _open_covenant(place_id))
	var lw: String = Covenant.leave_refusal(world, defs, pc)
	sheet.action("Leave %s" % nm, lw if lw != "" else "Go your own way, with no home: the next sheet says what that means.", lw == "", func():
		_confirm("Leave %s?" % nm, "You'd leave %s for good: no bed there, no home, no place at its table. Its stores are its people's, not yours. You could ask to live somewhere else, or settle where nobody lives." % nm, "Leave", func():
			if _command({"type": "leave_village"}):
				hud.toast("You've left %s. You strike out on your own." % nm, Palette.HEARTH, 6.0)))


func _open_covenant(place_id: String) -> void:
	_stop_time()
	var nm := _cap(Villages.name_of(world, place_id))
	sheet.open("Our covenant · %s" % nm)
	var now: String = Covenant.of(world, place_id)
	sheet.note("One thing nobody does within the bounds of %s. Its people keep it, mostly; anyone seen breaking it is thought less of, and one who keeps breaking it is told to go, then driven out." % nm, Palette.MUTED)
	for cid in Covenant.ORDER:
		var pick: String = cid
		sheet.action(Covenant.line(cid) + (" (kept now)" if now == cid else ""), "", now != cid, func():
			if _command({"type": "set_covenant", "covenant": pick}):
				hud.toast("%s keeps it now: %s" % [nm, Covenant.line(pick).to_lower()], Palette.GOOD, 4.0)
			_open_chores(place_id))
	if now != "":
		sheet.action("Keep no covenant", "Nothing forbidden within the bounds.", true, func():
			_command({"type": "set_covenant", "covenant": ""})
			_open_chores(place_id))
	sheet.fit()


func _open_declare(place_id: String) -> void:
	_stop_time()
	var nm := _cap(Villages.name_of(world, place_id))
	sheet.open("Our ways · %s" % nm)
	var now: String = Bent.declared(world, place_id)
	sheet.note("As its head, you have a say in what %s is about; the rest is its people. It turns slowly, over a season or so." % nm, Palette.MUTED)
	for th in Bent.ids(defs):
		var t: Dictionary = Bent.theme(defs, th)
		var pick: String = th
		sheet.action(("We are %s" % String(t.folk)) + (" (said)" if now == th else ""), "Given to %s." % String(t.ways), now != th, func():
			if _command({"type": "declare_bent", "theme": pick}):
				hud.toast("%s is for %s now, you've said." % [nm, String(t.ways)], Palette.GOOD, 4.0)
			_open_chores(place_id))
	if now != "":
		sheet.action("Say nothing of it", "Leave it to who you are, as any head.", true, func():
			_command({"type": "declare_bent", "theme": ""})
			_open_chores(place_id))
	sheet.fit()


## 0.49: a dwelling's door to the player, in words (systems/doors.gd): "Open to you: Bree thinks
## well of you", "Shut to you: ... Ask one of them if you could stay the night"; nothing for home.
func _door_note(s) -> void:
	if s == null or not Doors.is_dwelling(defs, s):
		return
	var words := Doors.door_words(world, defs, s, world.pc_entity())
	if words != "":
		sheet.note(words, Palette.GOOD if Doors.door(world, defs, s, world.pc_entity()).open else Palette.HEARTH)


## 0.45: whether a building of the player's own home has hospitality settings (systems/hospitality.gd).
## 0.88: shown at home whoever heads it; only the head may change them (Hospitality.head_refusal).
func _hosting_here(s: Dictionary) -> bool:
	return Hospitality.at_home(world, world.pc_entity(), s) and not Hospitality.keys_for(defs, s).is_empty()


## 0.45 (playtest: "Per-hut setting... settings on the store and well to let passers by use
## them"): each of a building's settings as a tap that turns it on or off, with what it does.
func _hosting_rows(s: Dictionary, again: Callable) -> void:
	if not _hosting_here(s):
		return
	sheet.heading("Travellers · this %s" % String(defs.get_def("structures", s.type).label).to_lower())
	var sid := int(s.id)
	var head_says := Hospitality.head_refusal(world, defs, world.pc_entity())   # 0.88: the head's to set
	if head_says != "":
		sheet.note(head_says, Palette.MUTED)
	for k in Hospitality.keys_for(defs, s):
		var on := Hospitality.is_on(s, k)
		var w: Array = Hospitality.words(k, on)
		var key := String(k)
		sheet.action("%s: %s" % [w[0], "yes" if on else "no"], w[1], head_says == "", func():
			_command({"type": "set_open", "structure": sid, "key": key, "on": not on})
			again.call())
	var guests := Hospitality.guests_here(world, defs, s)
	if not guests.is_empty():
		sheet.note(guests, Palette.GOOD)


func _open_chores(place_id: String, tapped = null) -> void:
	if _sleeping:
		return
	_stop_time()
	sheet.open("Chores · %s" % _cap(EventText._place(world, place_id)))
	ChoreList.settle(world, defs, world.pc_entity())   # 0.95: a chore you took on and saw to is off your hands
	var mine: Dictionary = world.pc_entity().ai.get("chore", {})
	var rows := Chores.rows(world, defs, place_id)
	if rows.is_empty():
		sheet.note("Nothing to see to here: no fields, animals, fires, or stores.", Palette.MUTED)
	for r in rows:
		if r[0] == "head":
			sheet.heading(r[1])
		elif r.size() > 4 and String(r[4]) != "":
			# 0.43 (playtest: "I should be able to ask someone to make this their priority"): a
			# chore of the player's own household, with Ask to put it to a housemate.
			var cid := String(r[4])
			var yours := String(mine.get("id", "")) == cid and String(mine.get("p", "")) == place_id   # 0.95: one you took on
			sheet.next_nav = true   # 0.51.1: the button opens a page
			sheet.row(String(r[1]) + (" Yours: a flag marks where." if yours else ""), "See to", func(): _open_ask_chore(place_id, cid), Palette.GOOD if yours else r[2], Callable(), Pictures.of(defs, String(r[3])) if String(r[3]) != "" else null)
		else:
			sheet.note(r[1], r[2], Pictures.of(defs, String(r[3])) if r.size() > 3 and String(r[3]) != "" else null)   # 0.39: the animal, crop or fire
	_land_note(place_id)   # 0.50: how worn the land is by casting, where it shows (or you read it)
	if Places.head_words(world, defs, place_id) != "":   # 0.83.3: who heads it
		sheet.note(Places.head_words(world, defs, place_id), Palette.MUTED)
	_ways_note(place_id)   # 0.54: what the village is given to, and why
	_repute_note(place_id)   # 0.59: what they've heard of you there
	if Projects.heads(world, defs, world.pc_entity(), place_id):   # 1.0: the head sets the village's project
		sheet.nav("Choose the village's project", "What everyone works at once the chores are done.", true, func(): _open_project(place_id))
	if Villages.may_rename(world, world.pc_entity(), place_id):   # 0.51: your village's name is yours to give
		var nm := _cap(Villages.name_of(world, place_id))
		sheet.nav("Rename %s" % nm, "As its head, give the village a name of your own. Everyone will know it by that name.", true, func(): _open_rename(place_id))
	if tapped != null:
		_door_note(tapped)   # 0.49: whether its door is open to you, and why
		_wear_rows(tapped, func(): _open_chores(place_id, tapped))   # 0.47: how this hut stands; mend it
		_hosting_rows(tapped, func(): _open_chores(place_id, tapped))   # 0.45
		_upgrade_rows(tapped, func(): _open_chores(place_id, tapped))   # 0.46: raise this hut to a stone house
	sheet.fit()


## 1.0 (sim/systems/projects.gd): the head of the village chooses what everyone works at once the
## chores are done, or drops it.
func _open_project(place_id: String) -> void:
	_stop_time()
	sheet.open("Project · %s" % _cap(EventText._place(world, place_id)))
	var pc := world.pc_entity()
	var now := Projects.words(world, defs, place_id)
	sheet.note(now if now != "" else "No project: once the chores are done, people rest or follow their own aims.", Palette.TEXT if now != "" else Palette.MUTED)
	var choices := [["food", "Lay more food by", "Gather food to fill the stores further."],
			["build", "Raise a new kind of building", "Something the village hasn't got yet."],
			["plant", "Dig another field", "More ground to sow."],
			["none", "No project", "People rest or follow their own aims."]]
	for c in choices:
		var k: String = c[0]
		var why := Projects.refusal(world, defs, pc, k)
		sheet.action(String(c[1]), why if why != "" else String(c[2]), why == "", func():
			if _command({"type": "set_project", "k": k}):
				_open_project(place_id))
	sheet.nav("Back", "", true, func(): _open_chores(place_id))
	sheet.fit()


## 0.57 (playtest: "I should be able to rename them once they're tame"): a row to give your cat,
## or the dog that follows you, a name (Livestock.name_refusal says who may).
func _name_row(who) -> void:
	if Livestock.name_refusal(world, defs, world.pc_entity(), who, "Name") != "":
		return
	var wid: int = who.id
	var they := Pets.is_pet(world, defs, who)   # 0.98: a companion or a household's cat is "them"; livestock "it"
	sheet.nav("Give %s a name" % (("them" if they else "it") if not who.ai.has("named") else who.name), "A name of your own. Everyone will call %s that." % ("them" if they else "it"), true, func(): _open_name_animal(wid))


func _open_name_animal(wid: int) -> void:
	var who = world.entities.get(wid)
	if who == null:
		return
	_stop_time()
	sheet.open("A name · %s" % who.name)
	var edit := LineEdit.new()
	edit.text = who.name if who.ai.has("named") else ""
	edit.placeholder_text = "Whiskers, Brindle…"
	edit.max_length = Villages.NAME_MAX
	edit.custom_minimum_size = Vector2(0, 44)
	edit.add_theme_font_size_override("font_size", UI.px(15))
	var field := UI.frame(Palette.PANEL)
	field.set_content_margin_all(8)
	field.shadow_size = 0
	for state in ["normal", "focus", "read_only"]:
		edit.add_theme_stylebox_override(state, field)
	edit.add_theme_color_override("font_color", Palette.TEXT)
	edit.add_theme_color_override("font_placeholder_color", Palette.MUTED)
	edit.add_theme_color_override("caret_color", Palette.HEARTH)
	sheet.add(edit)
	var done := func() -> void:
		edit.release_focus()
		DisplayServer.virtual_keyboard_hide()
	var name_it := func() -> void:
		done.call()
		if _command({"type": "name_animal", "animal": wid, "name": edit.text}):
			map_view.refresh_names([wid])   # 0.64: its label on the map at once
			hud.toast("It's %s now." % world.entities[wid].name, Palette.GOOD, 4.0)
			_open_animal(world.entities[wid])
	edit.text_submitted.connect(func(_t): name_it.call())
	sheet.action("Name it", "", true, name_it)
	sheet.action("Never mind", "", true, func():
		done.call()
		_open_animal(world.entities[wid]))
	sheet.fit()


## 0.67 (sim/systems/flags.gd): a flag on the minimap's tile `tile`, with a short note. The minimap
## steps aside while the sheet is up (the sheet's line stands over the keyboard: 0.64's lift) and
## comes back with the flag on it.
const FlagsSys := preload("res://sim/systems/flags.gd")

func _open_new_flag(tile: Vector2i) -> void:
	_stop_time()
	minimap.hide()
	var pc := world.pc_entity()
	sheet.open("A flag")
	var d: int = Combat.dist(pc.pos, tile) if pc.pos != null else -1
	sheet.note(("%d tiles %s" % [d, Places.bearing(Rect2i(pc.pos, Vector2i.ONE), tile)]) if d > 1 else "Here", Palette.MUTED)
	var edit := LineEdit.new()
	edit.placeholder_text = "Left raft here…"
	edit.max_length = FlagsSys.NOTE_MOST
	edit.custom_minimum_size = Vector2(0, 44)
	edit.add_theme_font_size_override("font_size", UI.px(15))
	var field := UI.frame(Palette.PANEL)
	field.set_content_margin_all(8)
	field.shadow_size = 0
	for state in ["normal", "focus", "read_only"]:
		edit.add_theme_stylebox_override(state, field)
	edit.add_theme_color_override("font_color", Palette.TEXT)
	edit.add_theme_color_override("font_placeholder_color", Palette.MUTED)
	edit.add_theme_color_override("caret_color", Palette.HEARTH)
	sheet.add(edit)
	var back := func() -> void:
		edit.release_focus()
		DisplayServer.virtual_keyboard_hide()
		sheet.close()
		minimap.reopen()   # (as it was left: the same zoom and place)
	var place := func() -> void:
		if _command({"type": "flag", "x": tile.x, "y": tile.y, "note": edit.text}):
			map_view.refresh_flags()
			back.call()
	edit.text_submitted.connect(func(_t): place.call())
	sheet.action("Place flag", "", true, place)
	sheet.action("Never mind", "", true, back)
	sheet.fit()
	edit.call_deferred("grab_focus")   # (the keyboard comes up with it on the phone)


## 0.67: a flag tapped on the minimap: its note, where it is, and Remove. A flag of what the player
## said yes to (FlagsSys.asked) has no Remove: it comes down by itself when the word is done.
func _open_flag(id: int) -> void:
	if id <= FlagsSys.ASKED_ID:
		_open_asked_flag(id)
		return
	var f: Dictionary = FlagsSys.by_id(world, id)
	if f.is_empty():
		return
	_stop_time()
	minimap.hide()
	var pc := world.pc_entity()
	var at := Vector2i(int(f.x), int(f.y))
	sheet.open("Flag · %s" % String(f.note))
	var d: int = Combat.dist(pc.pos, at) if pc.pos != null else -1
	var days: int = (world.time - int(f.get("t", world.time))) / Clock.DAY
	sheet.note("%s · %s" % [("%d tiles %s" % [d, Places.bearing(Rect2i(pc.pos, Vector2i.ONE), at)]) if d > 1 else "Here",
			"placed today" if days < 1 else ("%d days ago" % days)], Palette.MUTED)
	var back := func() -> void:
		sheet.close()
		minimap.reopen()   # (as it was left: the same zoom and place)
	sheet.action("Remove flag", "", true, func():
		if _command({"type": "unflag", "id": id}):
			map_view.refresh_flags()
			back.call())
	sheet.action("Back to the map", "", true, back)
	sheet.fit()


func _open_asked_flag(id: int) -> void:
	var f: Dictionary = FlagsSys.asked_by_id(world, defs, id)
	if f.is_empty():
		return
	_stop_time()
	minimap.hide()
	var pc := world.pc_entity()
	var at := Vector2i(int(f.x), int(f.y))
	sheet.open("Flag · %s" % String(f.note))
	var d: int = Combat.dist(pc.pos, at) if pc.pos != null else -1
	sheet.note(("%d tiles %s" % [d, Places.bearing(Rect2i(pc.pos, Vector2i.ONE), at)]) if d > 1 else "Here", Palette.MUTED)
	sheet.note("You said you'd help.", Palette.MUTED)
	sheet.action("Back to the map", "", true, func():
		sheet.close()
		minimap.reopen())
	sheet.fit()


## 0.51 (playtest: "Give it a name like Brackenford or eastwhatever"): naming the village you live
## in (or head), from its chore board: a line to type the name in, then Name it (the
## `rename_place` command says why not: too long, another place's name...).
func _open_rename(place_id: String) -> void:
	_stop_time()
	var was := _cap(Villages.name_of(world, place_id))
	sheet.open("Rename · %s" % was)
	sheet.note("A name for %s, of %d to %d letters. It is what everyone will call it from now on, on the map and in what is said and written." % [was, Villages.NAME_MIN, Villages.NAME_MAX], Palette.MUTED)
	var edit := LineEdit.new()
	edit.text = was
	edit.placeholder_text = "Ashford, Hollowmere…"
	edit.max_length = Villages.NAME_MAX
	edit.custom_minimum_size = Vector2(0, 44)
	edit.add_theme_font_size_override("font_size", UI.px(15))
	var field := UI.frame(Palette.PANEL)
	field.set_content_margin_all(8)
	field.shadow_size = 0
	for state in ["normal", "focus", "read_only"]:
		edit.add_theme_stylebox_override(state, field)
	edit.add_theme_color_override("font_color", Palette.TEXT)
	edit.add_theme_color_override("font_placeholder_color", Palette.MUTED)
	edit.add_theme_color_override("caret_color", Palette.HEARTH)
	sheet.add(edit)
	var done := func() -> void:
		edit.release_focus()   # (the keyboard goes with the line: a keyboard left up can leave Android's view shifted)
		DisplayServer.virtual_keyboard_hide()
	var name_it := func() -> void:
		done.call()
		if _command({"type": "rename_place", "place": place_id, "name": edit.text}):
			hud.toast("%s is called %s now." % [was, _cap(Villages.name_of(world, place_id))], Palette.GOOD, 5.0)
			_open_chores(place_id)
	edit.text_submitted.connect(func(_t): name_it.call())
	sheet.action("Name it", "", true, name_it)
	sheet.action("Keep the name", "Nothing changes.", true, func():
		done.call()
		_open_chores(place_id))
	sheet.fit()


## 0.47 (playtest: "buildings should require repair over time... ruins can be demolished but not
## rebuilt"): how a building stands (sound, weathered, in need of repair, failing), and Mend: a
## tenth of its materials and a little work (systems/wear.gd); once laid, how the mend is going.
## For a ruin: what it was, what may lie under it, and Clear it away.
func _wear_rows(s: Dictionary, again: Callable) -> void:
	var t := String(s.type)
	var label := String(defs.get_def("structures", t).label).to_lower()
	var sid := int(s.id)
	if Wear.clearable(defs, s):
		sheet.heading("A ruin")
		var was := String(s.get("was", ""))
		if was != "" and defs.has("structures", was):
			sheet.note(("It was a %s, and it burned down. %s" if int(s.get("burned", 0)) == 1 else "It was a %s, and nobody mended it. %s") % [String(defs.get_def("structures", was).label).to_lower(),
					"Something may still lie under the rubble: search it." if not Wear.left_in(s).is_empty() else "Nothing worth having is left under the rubble."], Palette.MUTED)
		var cpl = Wear.plan_on(world, sid)
		if cpl != null and cpl.has("rebuild"):   # 0.77: being raised again
			var rmiss: Dictionary = Building.missing(defs, cpl)
			sheet.note("Being raised again: %s; %s of work left." % [("still needs " + Building.materials_words(defs, rmiss)) if not rmiss.is_empty() else "everything is brought",
					_duration(int(Building.hours_left(defs, cpl) * 60.0))], Palette.HEARTH)
			return
		if cpl == null and Wear.rebuildable(defs, s):
			var rwhy: String = Wear.rebuild_refusal(world, defs, world.pc_entity(), s)
			var rlabel := String(defs.get_def("structures", was).label).to_lower()
			sheet.action("Raise the %s again" % rlabel, rwhy if rwhy != "" else "On its ruin: %s, and %s of work." % [
					Building.materials_words(defs, Wear.rebuild_inputs(defs, was)), _duration(int(Wear.rebuild_hours(defs, was) * 60.0))],
					rwhy == "", func():
						if _command({"type": "rebuild", "structure": sid}):
							hud.toast("Laid out: raising the %s again. Bring %s." % [rlabel, Building.materials_words(defs, Wear.rebuild_inputs(defs, was))], Palette.GOOD, 6.0)
						again.call())
		if cpl != null:
			sheet.note("Being cleared: %s of work left. Nothing comes of it but the ground." % _duration(int(Building.hours_left(defs, cpl) * 60.0)), Palette.HEARTH)
			return
		var cwhy: String = Wear.clear_refusal(world, defs, world.pc_entity(), s)
		sheet.action("Clear the %s away" % label, cwhy if cwhy != "" else "%s of work, shared by whoever helps; it gives nothing back, and frees the ground to build on. A ruin can't be mended or built back." % _duration(int(Wear.clear_hours(defs, s) * 60.0)),
				cwhy == "", func():
					if _command({"type": "clear_ruin", "structure": sid}):
						hud.toast("Laid out: clearing the %s." % label, Palette.GOOD, 6.0)
					again.call())
		return
	if not Wear.wears(defs, t):
		return
	var c := Wear.condition(s)
	sheet.heading("How it stands · %s" % Wear.condition_words(s))
	var tone: Color = Palette.GOOD if c >= Wear.SOUND else (Palette.TEXT if c >= Wear.WEATHERED else (Palette.HEARTH if c >= Wear.FAILING else Palette.DANGER))
	var props: Dictionary = defs.get_def("structures", t).get("properties", {})
	var bits := PackedStringArray()
	if c < Wear.WEATHERED and (props.has("insulation") or props.has("weatherproofing")):
		bits.append("the roof leaks: the rain gets in" if c < Wear.FAILING else "it keeps out less of the cold and the wet")
	if c < Wear.WEATHERED and s.has("storage"):
		bits.append("food in it goes off sooner")
	var left := Wear.time_left_words(defs, s)
	sheet.note("%s%s" % [("Left untended it falls to ruin in %s." % left) if left != "" else "", (" Worn: %s." % "; ".join(bits)) if not bits.is_empty() else ""], tone)
	var pl = Wear.plan_on(world, sid)
	if pl != null and pl.has("mend"):
		var miss: Dictionary = Building.missing(defs, pl)
		sheet.note("Being mended: %s; %s of work left." % [("still needs " + Building.materials_words(defs, miss)) if not miss.is_empty() else "everything is brought",
				_duration(int(Building.hours_left(defs, pl) * 60.0))], Palette.HEARTH)
		return
	var why: String = Wear.mend_refusal(world, defs, world.pc_entity(), s)
	sheet.action("Mend the %s" % label, why if why != "" else "Needs %s; %s of work. It puts back half of what it can wear." % [Wear.mend_words(defs, t), _duration(int(Wear.mend_hours(defs, t) * 60.0))],
			why == "", func():
				if _command({"type": "mend", "structure": sid}):
					hud.toast("Laid out: mending the %s. Bring %s." % [label, Wear.mend_words(defs, t)], Palette.GOOD, 6.0)
				again.call())


## 0.77: a building alight (how far gone, Fight the fire), or one that would burn (Set it alight,
## a second sheet with who is watching, as stealing has); a glow-lantern's charge.
func _fire_rows(s: Dictionary, again: Callable) -> void:
	var pc := world.pc_entity()
	var sid := int(s.id)
	if s.has("fire"):
		sheet.heading("On fire")
		sheet.note(Burning.state_words(s), Palette.DANGER)
		if pc.action != null and String(pc.action.get("type", "")) == "fight_fire" and int(pc.action.get("structure", -1)) == sid:
			sheet.note("You're beating at it. Let time run.", Palette.HEARTH)
			return
		var why := "" if Fire.touches(defs, s, pc.pos) else "Get beside it first."
		sheet.action("Fight the fire", why if why != "" else ("Beat at it until it's out. %s" % Burning.water_words(world, defs, s, pc)), why == "", func():
			if _command({"type": "fight_fire", "structure": sid}):
				_begin()
				sheet.close())
		return
	if bool(defs.get_def("structures", String(s.type)).get("burns", {}).get("magic", false)):
		sheet.heading("Its light")
		_glow_row(s, again)
		return
	if not Burning.burnable(defs, String(s.type)):
		return
	var no: String = Burning.refusal(world, defs, pc, s)
	if no == "" or Burning.has_torch(world, defs, pc):
		sheet.action("Set it alight", no if no != "" else "With your torch. It smoulders first, then catches.", no == "", func(): _open_set_alight(s))


func _open_set_alight(s: Dictionary) -> void:
	var pc := world.pc_entity()
	var sid := int(s.id)
	var label := String(defs.get_def("structures", String(s.type)).label).to_lower()
	var place: String = Wear.place_of(world, s)
	sheet.open("Set the %s alight?" % label)
	var mine := place == "" or place == Places.home_id(world, pc)
	if mine:
		sheet.note("It smoulders first and catches within the hour. What's in it may be lost.", Palette.TEXT)
	else:
		sheet.note("It's %s's. Burning it is a crime: what's in it is lost, and they won't forget it." % EventText._place(world, place), Palette.TEXT)
		var w := Theft.watchers(world, place, pc.pos, pc.id)
		var seen: Array = w[0]
		if not seen.is_empty():
			sheet.note("%s %s watching. They'll see it, think far less of you, and the word will go round." % [
					Work.list_words(seen.map(func(m): return m.name)), "is" if seen.size() == 1 else "are"], Palette.DANGER)
		else:
			sheet.note("Nobody is watching. Anyone near will still run to put it out.", Palette.MUTED)
	sheet.nav("Leave it", "Walk away.", true, func(): _open_building(s))
	var deed := sheet.sure_action("Set it alight", "", true, func():
		if _command({"type": "set_alight", "structure": sid}):
			sheet.close())
	Sheet.tint(deed, Palette.DANGER)
	sheet.fit()


## A glow-lantern: how long it shines, and a cast into it (or why not). 1 if it can be done.
func _glow_row(s: Dictionary, again: Callable) -> int:
	var pc := world.pc_entity()
	var sid := int(s.id)
	var sings: bool = pc.skills.has(Oaksong.SKILL)
	var state := "Shining: about %s left." % _duration(int(Fire.hours_left(defs, s) * 60.0)) if Fire.lit(s) else ("Dark. A song or a cast brings it back." if sings else "Dark. A cast brings it back.")
	var spell: String = Burning.charge_spell(defs, pc)
	var n := 0
	if sings and defs.has("processes", Oaksong.WAKE):   # 0.98 (oak_lantern): woken by Oaksinging's song, any season (Work's round)
		var wd: Dictionary = defs.get_def("processes", Oaksong.WAKE)
		var wwhy: String = "Stand beside it." if not Fire.touches(defs, s, pc.pos) else String(Work.check(world, defs, pc, Oaksong.WAKE).why)
		var price := "It costs %d rest (more on strained land) and strains the land as songs do." % int(wd.get("sung", {}).get("rest", 0))
		var wsub: String = ("%s %s" % [state, wwhy]) if wwhy != "" else ("%s About %d hours of light. %s" % [state, int(wd.wakes_lantern.hours), price])
		sheet.action("Sing it awake", wsub, wwhy == "", func(): _start_work(Oaksong.WAKE, false), "", Pictures.stat("light"))
		n += 1 if wwhy == "" else 0
		if spell == "":
			return n
	var why := ""
	if spell == "":
		why = "It takes Hearthglow or Glimmer cast into it: you know neither."
	elif not Fire.touches(defs, s, pc.pos):
		why = "Stand beside it."
	else:
		why = Magic.can_cast(world, defs, pc, spell, pc)
	var sp_label: String = String(defs.get_def("spells", spell).label) if spell != "" else "a spell"
	sheet.next_icon = Pictures.spell(defs, spell) if spell != "" else Pictures.stat("light")   # 0.99 (spade_icon)
	sheet.action("Cast %s into it" % sp_label, ("%s %s" % [state, why]) if why != "" else ("%s It costs what the spell costs, and strains the land as casts do." % state), why == "", func():
		_command({"type": "charge_lantern", "structure": sid})
		again.call())
	return n + (1 if why == "" else 0)


## Do: in someone else's village with a torch, raze it; in a razed one with salt, salt its ground.
func _raze_rows(pc, back: Callable) -> int:
	var here := Burning.place_near(world, pc.pos)
	if here == "" or here == Places.home_id(world, pc):
		return 0
	var here_label := EventText._place(world, here)
	if Salt.struck(world, here):
		var sno: String = Salt.refusal(world, defs, pc, here)
		if sno == "Its ground is salted already.":
			return 0
		sheet.heading(here_label)
		sheet.sure_action("Salt its ground", sno if sno != "" else "%d salt over its ground: nothing will grow there and nobody will settle it for about %d years." % [Salt.needed(world, here), int(Salt.YEARS)],
				sno == "", func():
					if _command({"type": "salt_earth"}):
						back.call())
		return 1 if sno == "" else 0
	if not Burning.has_torch(world, defs, pc) or Newcomer.lives_there(world, here) == false:
		return 0
	var no: String = Burning.raze_refusal(world, defs, pc, here)
	sheet.heading(here_label)
	var deed := sheet.sure_action("Raze the village", no if no != "" else "Every building of %s that will burn, set alight at once. Its people will fight the fires, then flee or yield; the word will go everywhere." % here_label,
			no == "", func():
				if _command({"type": "raze"}):
					sheet.close())
	Sheet.tint(deed, Palette.DANGER)
	return 1 if no == "" else 0


## 0.46 (playtest: "Need to be able to upgrade buildings, e.g. hut to stone house"): a building's
## better kind, as a row on its sheet: what raising it takes, or why not yet; once laid, how
## it stands. The old one stands and works until it's done (systems/upgrades.gd).
func _upgrade_rows(s: Dictionary, again: Callable) -> void:
	var to := Upgrades.target(defs, String(s.type))
	if to == "":
		return
	var label := String(defs.get_def("structures", String(s.type)).label).to_lower()
	var tl := String(defs.get_def("structures", to).label).to_lower()
	sheet.heading("Raise it · a %s" % tl)
	var pl = Upgrades.plan_on(world, int(s.id))
	if pl != null:
		var miss: Dictionary = Building.missing(defs, pl)
		sheet.note("Being raised to a %s: %s; %s of work left. The %s stands and is used meanwhile." % [tl,
				("still needs " + Building.materials_words(defs, miss)) if not miss.is_empty() else "everything is brought",
				_duration(int(Building.hours_left(defs, pl) * 60.0)), label], Palette.HEARTH, Pictures.of(defs, "structure:" + to))
		return
	var why: String = Upgrades.refusal(world, defs, world.pc_entity(), s)
	var hours := Upgrades.labour_hours(defs, String(s.type), to)
	var sub := "Needs %s; %s of work. The %s stands and is lived in until the %s is done." % [Upgrades.needs_words(defs, s), _duration(int(hours * 60.0)), label, tl]
	var n_span: int = Upgrades.span_of(world, defs, s).size()
	if defs.get_def("structures", String(s.type)).has("bridge"):   # 0.57: a bridge is raised a span at a time
		sub = "%s %s of work%s. The %s stays walkable until the stone is in." % [("Each of its %d sections needs %s;" % [n_span, Upgrades.needs_words(defs, s)]) if n_span > 1 else "Needs %s;" % Upgrades.needs_words(defs, s),
				_duration(int(hours * 60.0)), " each" if n_span > 1 else "", label]
	var sid := int(s.id)
	sheet.next_icon = Pictures.of(defs, "structure:" + to)
	sheet.action(Upgrades.action_words(defs, s), sub if why == "" else why, why == "", func():
		if _command({"type": "upgrade", "structure": sid}):
			hud.toast("A %s planned over the %s. Bring %s." % [tl, label, Upgrades.needs_words(defs, s)], Palette.GOOD, 7.0)
		again.call(), Buildings.purpose(defs, to))


## 0.43: who of the household could see to a chore: each housemate with whether they'd take
## it on (sim/systems/chore_list.gd's refusal: too far, asleep, can't, their regard); a tap
## asks them (`ask_chore`), and the answer comes back as their reply.
func _open_ask_chore(place_id: String, cid: String) -> void:
	var pc := world.pc_entity()
	sheet.open("See to it · %s" % _cap(EventText._place(world, place_id)))
	sheet.note(ChoreList.chore_words(world, defs, place_id, cid), Palette.TEXT)
	# 0.95 (the designer: "should be able to pick up chores for myself and get a flag"): see to it yourself
	var mine: Dictionary = pc.ai.get("chore", {})
	if String(mine.get("id", "")) == cid and String(mine.get("p", "")) == place_id:
		sheet.action("Give it up", "It's yours until it's done, or for a day: a flag marks where.", true, func():
			_command({"type": "drop_chore"})
			_open_chores(place_id))
	else:
		var twhy := ChoreList.take_refusal(world, defs, pc, place_id, cid)
		sheet.action("I'll see to it", twhy if twhy != "" else "Yours until it's done, or for a day; the household leaves it to you, and a flag marks where.", twhy == "", func():
			if _command({"type": "take_chore", "place": place_id, "chore": cid}):
				hud.toast("A flag marks where.", Palette.TEXT)
			_open_chores(place_id))
	sheet.note("Whoever agrees makes it their priority until it's done.", Palette.MUTED)
	var anyone := false
	for e in Priorities.members(world, place_id):
		if e.id == pc.id:
			continue
		anyone = true
		var e_id: int = e.id
		var why := ChoreList.refusal(world, defs, pc, e, place_id, cid)
		var busy := Requests.busy_words(world, defs, e) if why == "" else ""
		sheet.action("Ask %s" % e.name, why if why != "" else (busy if busy != "" else "Regard %d." % roundi(Social.opinion(world, e.id, pc.id))), why == "", func():
			_command({"type": "ask_chore", "of": e_id, "chore": cid})
			_open_chores(place_id))
	if not anyone:
		sheet.note("Nobody else lives here.", Palette.MUTED)
	sheet.nav("Back", "", true, func(): _open_chores(place_id))
	sheet.fit()


## 0.38: what someone knows that the player hasn't heard.
func _news_new_from(who) -> int:
	return News.untold(world, who, world.pc_entity()).size()   # 0.57: what asking would bring, by News's own rule


## 0.53 (playtest: "if Ask what's new doesn't have anything actually new, don't show anything"):
## nothing new is a line on the screen and the Talk sheet stays; news opens News (only what's
## new); only prices open Prices.
func _after_asking(who_id: int) -> void:
	var pc := world.pc_entity()
	var told := 0
	if not world.events.is_empty() and world.events[-1].kind == "asked_news":
		told = int(world.events[-1].data.get("told", 0))
	if told == 0:
		hud.toast("%s has nothing you hadn't heard." % EventText._name(world, who_id), Palette.MUTED, 3.0)
		return
	var news_n := 0
	for it in pc.ai.get("news", []):
		if int(it.get("got", -1)) == world.time and int(it.get("by", -1)) == who_id and String(it.k) != "prices":
			news_n += 1
	_open_news("news" if news_n > 0 else "prices", true)


## News and prices (0.38, sim/systems/news.gd): everything the player has heard, freshest
## first, what's new since the last look marked; and what things cost where, as last heard.
func _open_news(which: String, asked := false) -> void:
	if not world.pc_entity().alive:
		return
	_stop_time()
	var pc := world.pc_entity()
	var read_at: int = int(pc.ai.get("news_read_at", 0))
	var all := which == "all"   # 0.53: everything heard, not just what's new
	if all:
		which = "news"
	sheet.open("News" if which == "news" else "Prices")
	sheet.min_frac = 1.0   # 0.92.1: a tabbed sheet opens full height
	# 0.99 (news_tab_icons; the designer: "Healers, Smiths, Teachers, Traders have an icon and help
	# text, let's add Icons and Help Text to the News and Prices buttons too"): the two tabs are rows
	# of the same kind, a pair, the one showing lit.
	sheet.begin_pairs()
	for t in NEWS_TABS:
		var tab: String = t[0]
		var b: Button = sheet.action(String(t[1]), String(t[2]), true, func(): _open_news(tab), "", _news_tab_icon(tab))
		b.set_meta("news_tab", tab)
		if which == tab:
			Sheet.tint(b, Palette.HEARTH)
	sheet.end_pairs()
	var mine := News.carried(world, pc)
	if which == "news":
		_news_filters()
	if which == "news" and _news_find != "":
		_news_found(pc, mine)
	elif which == "news":
		var items := mine.filter(func(it): return it.k != "prices")
		if items.is_empty():
			sheet.note("Nothing heard lately.", Palette.TEXT)   # 0.82: how news travels is Help's (News and prices)
		# 0.53 (playtest: "trim the News sheet to only show stuff I haven't seen before; most of the
		# time it's a big page of stuff I already know"): only what someone told you since you last
		# looked, and not what you saw yourself or was said aloud as you heard it. Everything heard
		# is a row away (`all`).
		var fresh := items.filter(func(it): return int(it.get("got", 0)) > read_at and int(it.get("by", -1)) >= 0 and int(it.get("said", 0)) == 0)
		var shown: Array = items if all else fresh
		if not items.is_empty() and shown.is_empty():
			sheet.note("Nothing new since you last looked.", Palette.MUTED)
		# 0.82 (the designer: "News: icons and section breaks"): a picture by each piece for its kind,
		# and a heading a day (Today, Yesterday, This week, Earlier)
		var section := ""
		for it in shown:
			var days := int((world.time - int(it.t)) / Clock.DAY)
			var sec := "Today" if days < 1 else ("Yesterday" if days < 2 else ("This week" if days < 7 else "Earlier"))
			if sec != section:
				section = sec
				sheet.heading(sec)
			# 0.65 (phase 2): a mark by what matters to you (hearth, as before: it isn't always bad news)
			var mine_too: bool = News.matters(world, defs, pc, it)
			var src := NewsText.source(world, it)
			sheet.add(_news_row(it, NewsText.words(world, defs, it, pc), _cap(NewsText.ago(world, int(it.t))) + ("" if src == "" else " · " + src), mine_too))
		if not all and items.size() > fresh.size():
			sheet.nav("Everything you've heard (%d)" % items.size(), "Freshest first, what you saw yourself too", true, func(): _open_news("all"))
		elif all:
			sheet.nav("Only what's new", "", true, func(): _open_news("news"))
	else:
		var home_id := Places.home_id(world, pc)
		var books := mine.filter(func(it): return it.k == "prices" and String(it.p) != home_id)
		if books.is_empty():
			sheet.note("No prices heard yet.", Palette.TEXT)   # 0.82: no how-to on screens; Help (News and prices) says how
		for it in books:
			var src := NewsText.source(world, it)
			sheet.heading("%s · %s" % [_cap(NewsText.place(world, String(it.p))), NewsText.ago(world, int(it.t))])
			var food := float(it.get("f", 10)) / 10.0
			sheet.note("Food is %s%s" % [NewsText.dearness(food), "." if src == "" else ". " + src], Palette.HEARTH if food >= float(defs.config.trade.rumour_at) else Palette.MUTED)
			var was: Dictionary = it.get("was", {})
			# 0.65 (phase 2): each staple a chip, its picture and its price in coin: green when cheap,
			# red when dear, an arrow when it is rising or falling; the words in the card a tap shows
			var chips := []
			var said := PackedStringArray()
			for r in NewsText.price_rows(defs, it, Trade.coin_worth(world, defs)):
				var item: String = r[3]
				var move := ""
				var mark := ""
				if was.has(item) and float(was[item]) > 0.0:
					var change: float = float(it.w[item]) / float(was[item])
					move = ", rising" if change >= 1.1 else ", falling" if change <= 0.9 else ""
					mark = "up" if change >= 1.1 else ("down" if change <= 0.9 else "")
				var dear := NewsText.dearness(r[2])
				chips.append({"icon": UI.icon(defs, item), "text": "%.1f" % float(r[1]), "tone": "good" if dear == "cheap" else ("bad" if dear.ends_with("dear") else ""), "mark": mark})
				said.append("%s: %.1f coin · %s%s" % [r[0], r[1], dear, move])
			if not chips.is_empty():
				sheet.chip_line(chips)
				sheet.more(", ".join(said.slice(0, 2)) + ("…" if said.size() > 2 else ""), _cap(NewsText.place(world, String(it.p))), "\n".join(said))
	_hold_world()
	pc.ai["news_read_at"] = world.time
	pc.ai["news_unread"] = 0
	_refresh_menu()
	sheet.fit()


## 0.96 (playtest: "News more useful: filter buttons (find a healer: news about who is known for
## healing; smiths, teachers, traders...)"): four buttons over the News tab, two to a line. A tap
## shows who the household has word of for that need (sim/systems/news_find.gd), nearest first,
## then the news that goes with it; a second tap on the lit one goes back to the news.
var _news_find := ""
const NEWS_FINDS := [["healers", "Healers", "Who is known for healing"], ["smiths", "Smiths", "Who works iron"],
		["teachers", "Teachers", "Who could teach you a skill you lack"], ["traders", "Trading", "Where to find goods, and traders about"]]   # 1.2 (trading_search): was Traders

const NEWS_TABS := [["news", "News", "What you've heard, and who told you"], ["prices", "Prices", "What things fetch in each place you've word of"]]

func _news_tab_icon(tab: String) -> Texture2D:
	return Pictures.stat("news") if tab == "news" else Pictures.of(defs, "item:coin")


func _news_find_icon(kind: String) -> Texture2D:
	match kind:
		"healers": return Pictures.skill(defs, "medicine")
		"smiths": return Pictures.skill(defs, "smithing")
		"teachers": return Pictures.stat("skills")
		_: return Pictures.stat("pack")


func _news_filters() -> void:
	sheet.begin_pairs()
	for f in NEWS_FINDS:
		var kind: String = f[0]
		var lit := _news_find == kind
		var b: Button = sheet.action(("● " if lit else "") + String(f[1]), String(f[2]), true, func():
			_news_find = "" if _news_find == kind else kind
			_open_news("news"), "", _news_find_icon(kind))
		b.set_meta("news_find", kind)
		if lit:
			Sheet.tint(b, Palette.HEARTH)
	sheet.end_pairs()


## The people found for the lit filter, then the news pieces of its kinds.
func _news_found(pc, mine: Array) -> void:
	var f: Array = NEWS_FINDS.filter(func(x): return x[0] == _news_find)[0]
	var found := NewsFind.find(world, defs, pc, _news_find)
	if _news_find == "traders":
		_trade_search_box(pc)
		found = found.filter(func(r): return String(r.what) == "a trader")
		sheet.heading("Traders you have word of")
	else:
		sheet.heading(String(f[1]) + " you have word of")
	if found.is_empty():
		sheet.note("Nobody you have word of. Visiting villages and asking what's new widens it.", Palette.MUTED)
	for r in found:
		var where := ""
		if r.at != null:
			where = NewsText.bearing(world, pc, r.at)
			where = "" if where == "" else " · " + where
		var row := _news_row({"k": "find_" + _news_find}, "%s, %s" % [String(r.name), String(r.what)], _cap(String(r.place)) + where, false)
		row.set_meta("found", int(r.id))
		sheet.add(row)
	var kinds: Array = NewsFind.NEWS_KINDS.get(_news_find, [])
	var items := mine.filter(func(it): return String(it.k) in kinds)
	if not items.is_empty():
		sheet.heading("Word going round")
		for it in items:
			var src := NewsText.source(world, it)
			sheet.add(_news_row(it, NewsText.words(world, defs, it, pc), _cap(NewsText.ago(world, int(it.t))) + ("" if src == "" else " · " + src), News.matters(world, defs, pc, it)))


## 1.2 (trading_search; the designer: "if I need linen (which I do) where can I find it, and where is it
## cheap"): Trading's search box, and under it the goods it finds (NewsFind.goods): where each is, how
## many, and what one costs there in coin, cheapest first. The rows are made again as the words change,
## in their own box, so the keyboard stays up. Meta "trade_search" on the box, "good" {item, place} rows.
var _trade_query := ""

func _trade_search_box(pc) -> void:
	sheet.heading("Find goods")
	var search := HistoryScreens._search_box()
	search.placeholder_text = "Linen, iron, salt..."
	search.remove_meta("obit_search")
	search.set_meta("trade_search", true)
	sheet.add(search)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 6)
	box.mouse_filter = Control.MOUSE_FILTER_PASS
	box.set_meta("trade_goods", true)
	sheet.add(box)
	var show := func(text: String) -> void:
		_trade_query = text
		for c in box.get_children():
			box.remove_child(c)
			c.queue_free()
		_trade_rows(box, pc, text)
		sheet.fit()
	search.text = _trade_query
	search.text_changed.connect(show)
	search.text_submitted.connect(func(_t): search.release_focus())
	_trade_rows(box, pc, _trade_query)


func _trade_rows(box: VBoxContainer, pc, text: String) -> void:
	if text.strip_edges().length() < NewsFind.QUERY_LEAST:
		box.add_child(UI.label("Type what you're after to see where it is, and where it's cheap.", 13, Palette.MUTED))
		return
	var rows := NewsFind.goods(world, defs, pc, text)
	if rows.is_empty():
		var any := not NewsFind.matching(defs, text).is_empty()
		box.add_child(UI.label("Nobody you have word of has any." if any else "Nothing goes by that name.", 13, Palette.MUTED))
		return
	var first := ""
	for r in rows:
		var item := String(r.item)
		var cheapest := item != first
		first = item
		var who := "%s carries %d" % [String(r.name), int(r.qty)] if int(r.trader) >= 0 else "%d in their stores" % int(r.qty)
		var where := NewsText.bearing(world, pc, r.at) if r.at != null else ""
		var row := _news_row({"k": "find_traders"}, "%s %s, %.1f coin each" % [_cap(String(defs.get_def("items", item).label)), String(r.where), float(r.price)],
				who + ("" if where == "" else " · " + where), cheapest)
		var pic := row.get_child(0) as TextureRect
		if pic != null:
			pic.texture = UI.icon(defs, item)
		row.set_meta("good", {"item": item, "place": String(r.place)})
		box.add_child(row)


## 0.82: the picture for a kind of news (`NewsText.words`'s kinds).
const NEWS_ICONS := {"died": "grave", "fell_ill": "heal", "outbreak": "heal", "raided": "intent_aggressive", "band": "band", "far_band": "band",
		"wolves": "intent_aggressive", "greedy": "intent_aggressive", "pursuers": "intent_flee", "livestock_killed": "hurt", "crop_failed": "food",
		"born": "newcomer", "joined": "newcomer", "store_empty": "food", "trader": "pack", "far_hard": "food", "far_empty": "food", "far_abandoned": "realm",
		"prices": "esteem", "tribute": "realm", "plea": "talk", "site": "range", "year": "time", "strained": "light", "restless": "grave", "ore": "tool",
		"find_healers": "heal", "find_smiths": "tool", "find_teachers": "skills", "find_traders": "pack"}

## 0.82: one piece of news as a row: its picture, its words (hearth when it matters to you), and
## when and from whom under them. Meta "news_icon": the kind's picture id (the checks).
func _news_row(it: Dictionary, words: String, under: String, matters: bool) -> Control:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	row.mouse_filter = Control.MOUSE_FILTER_PASS
	var pic := TextureRect.new()
	var id: String = NEWS_ICONS.get(String(it.get("k", "")), "news")
	pic.texture = Pictures.stat(id)
	pic.custom_minimum_size = Vector2(26, 26)
	pic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	pic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	pic.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	pic.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	pic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(pic)
	row.set_meta("news_icon", id)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 0)
	box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	box.mouse_filter = Control.MOUSE_FILTER_PASS
	box.add_child(UI.label(words, 14, Palette.HEARTH if matters else Palette.TEXT))
	box.add_child(UI.label(under, 12, Palette.NOTE))
	row.add_child(box)
	return row


func _open_almanac(key := "") -> void:
	almanac.open(Almanac.known(world), _almanac_words, key)


## The Recipes tab of Skills: everything that can be made or built, by where it's done.
func _open_recipes() -> void:
	var pc := world.pc_entity()
	sheet.open("Recipes")
	_skills_tabs("recipes")
	sheet.note("Hold a line to read about the thing. Green: you could do it with what you carry (in the right place). Grey: not known yet.", Palette.MUTED)
	var groups := {}   # heading -> [process ids]
	var order := ["By hand, anywhere", "At a lit fire", "At a drying rack", "At a lit forge", "With your animals", "Gathered"]
	for pid in defs.listed("processes"):
		var d: Dictionary = defs.get_def("processes", pid)
		if Farming.is_crop_work(d) or d.outputs.is_empty() and not d.has("animal_work") or not _knows_lore(pc, pid) or Livestock.is_feed(d):   # (0.79: what an animal eats is no recipe)
			continue
		var req: Dictionary = d.get("requires", {})
		var head := "By hand, anywhere"
		if d.has("animal_work"):
			head = "With your animals"
		elif String(d.get("kind", "")) == "gather":
			head = "Gathered"
		elif req.has("station"):
			head = {"fire": "At a lit fire", "drying": "At a drying rack", "forge": "At a lit forge"}.get(String(req.station), "By hand, anywhere")
		if not groups.has(head):
			groups[head] = []
		groups[head].append(pid)
	for head in order:
		if not groups.has(head):
			continue
		sheet.begin_fold("%s (%d)" % [head, groups[head].size()], "r:" + head)
		for pid in groups[head]:
			var d: Dictionary = defs.get_def("processes", pid)
			var out_item: String = String(d.outputs[0].item) if not d.outputs.is_empty() else ""
			var have: bool = d.inputs.all(func(i): return Inventory.count(pc.inventory, i.item) >= int(i.qty)) and (not bool(d.get("requires", {}).get("taught", false)) or Work.knows_skill(defs, pc, String(d.get("skill", ""))))
			var title: String = ("%s ×%d" % [String(defs.get_def("items", out_item).label), int(d.outputs[0].qty)]) if out_item != "" else String(d.label)
			if out_item != "":
				sheet.next_info = func(): _item_card(out_item)
			var known: bool = Knowledge.can_make(defs, pc, pid)   # 0.68: what you don't know yet is marked, and muted
			sheet.row("%s\n%s%s" % [title, _recipe_line(d), "" if known else " · not known yet"], "", Callable(), (Palette.GOOD if have else Palette.TEXT) if known else Palette.MUTED, Callable(), UI.icon(defs, out_item) if out_item != "" else null)
		sheet.end_fold()
	var crops := defs.listed("crops")
	if not crops.is_empty():
		sheet.begin_fold("In a field (%d)" % crops.size(), "r:field")
		for cid in crops:
			var c: Dictionary = defs.get_def("crops", cid)
			var yields := []
			for y in c.get("yields", []):
				yields.append(defs.count_words(String(y.item), int(y.qty)))
			var first: String = String(c.yields[0].item) if not c.get("yields", []).is_empty() else ""
			if first != "":
				sheet.next_info = func(): _item_card(first)
			sheet.row("%s\nSown from %s · ripe in %d days, tended every %d · gives %s" % [c.label, String(defs.get_def("items", String(c.seed)).label).to_lower(), int(c.grow_days), int(c.needs_tending_every_days), Work.list_words(yields)],
					"", Callable(), Palette.TEXT, Callable(), UI.icon(defs, first) if first != "" else null)
		sheet.end_fold()
	var built := []
	for sid in defs.listed("structures"):
		if defs.get_def("structures", sid).has("build"):
			built.append(sid)
	sheet.begin_fold("Buildings (%d)" % built.size(), "r:build")
	for sid in built:
		var sd: Dictionary = defs.get_def("structures", sid)
		var need := _inputs(sd)
		var sknown: bool = Knowledge.knows(world, defs, pc, Knowledge.structure_key(sid))   # 0.68
		sheet.row("%s\n%s · %s of work%s%s" % [sd.label, ("Needs " + Building.materials_words(defs, need)) if not need.is_empty() else "No materials",
				_duration(int(float(sd.build.labour_hours) * 60.0)), (" · " + String(defs.get_def("skills", String(sd.build.skill)).label).to_lower()) if sd.build.has("skill") else "", "" if sknown else " · not known yet"],
				"", Callable(), Palette.TEXT if sknown else Palette.MUTED)
	sheet.end_fold()
	sheet.fit(0.8)


## Skills and Recipes share the sheet as tabs.
func _skills_tabs(which: String) -> void:
	sheet.min_frac = 1.0   # 0.92.1: a tabbed sheet opens full height
	var tabs := HBoxContainer.new()
	tabs.add_theme_constant_override("separation", 6)
	for t in [["you", "You", _open_character], ["skills", "Skills", _open_skills], ["recipes", "Recipes", _open_recipes]]:
		var b := UI.button(t[1], t[2])
		b.toggle_mode = true
		b.set_pressed_no_signal(which == t[0])
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.clip_text = true   # 1.2.2 (pack_tabs_fit)
		b.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		tabs.add_child(b)
	sheet.add(tabs)


## How many to store or take (a long press on the row): −10 −1 [n] +1 +10, All, and the deed.
## 0.57: Take: all of a stack from the store, or as much as the pack has room for (0.63: the picker's
## deed for Take, which says when the pack took fewer).
func _take_all(item: String, most: int, q := -1) -> void:
	var pc := world.pc_entity()
	var before := Inventory.count(pc.inventory, item)
	var cmd := {"type": "take", "item": item, "qty": most}
	if q >= 0:
		cmd["q"] = q
	_command(cmd)
	var got := Inventory.count(pc.inventory, item) - before
	if got > 0 and got < most:
		hud.toast("Took %d of %d: the pack has no room for more." % [got, most], Palette.TEXT, 4.0)
	_open_pack(true)


## 0.58 (playtest: the fill bar "visually unappealing on the main map": into the store's sheet):
## how many of a store's kinds are taken, as a bar the sheet's width (green, amber from 75%,
## red when full) over "12 of 20 kinds".
func _fill_bar_row(s: Dictionary) -> void:
	var slots := int(defs.get_def("structures", String(s.type)).get("storage", {}).get("slots", 0))
	if slots <= 0:
		return
	var share := MapView.fill_share(defs, s)
	var bar := Control.new()
	bar.name = "FillBar"
	bar.custom_minimum_size = Vector2(0, UI.px(10))
	bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var colour: Color = Palette.DANGER if share >= 1.0 else (Palette.HEARTH if share >= MapView.FILL_NEARLY else Palette.GOOD)
	bar.draw.connect(func():
		bar.draw_rect(Rect2(Vector2.ZERO, bar.size), Color(0.08, 0.07, 0.06, 0.75))
		if share > 0.0:
			bar.draw_rect(Rect2(Vector2.ZERO, Vector2(maxf(2.0, bar.size.x * share), bar.size.y)), colour))
	bar.set_meta("share", share)
	sheet.add(bar)
	sheet.note("%d of %d kinds%s" % [s.storage.size(), slots, " · full" if share >= 1.0 else (" · nearly full" if share >= MapView.FILL_NEARLY else "")],
			colour if share >= MapView.FILL_NEARLY else Palette.MUTED)


## 0.63: as many of `item` (of `most` in the store) as the pack has room for, at least one.
func _take_room(item: String, most: int) -> int:
	return clampi(Inventory.room_for(defs, world.pc_entity(), item), 1, maxi(1, most))


## `start`: the count it opens at (0.63: Take's is what the pack has room for), else all of it.
func _open_quantity(item: String, most: int, verb: String, q := -1, start := -1) -> void:
	var label: String = Quality.words(defs, item, maxi(q, 0))
	var n := {"v": clampi(start, 1, most) if start > 0 else most}
	sheet.open("%s how many %s?" % [verb, label])
	var box := HBoxContainer.new()
	box.add_theme_constant_override("separation", 6)
	var count := UI.label(str(n.v), 22, Palette.HEARTH)
	count.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	count.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var deed := sheet.action("%s %d" % [verb, n.v], "", true, func():
		if verb == "Steal":  # 0.22: choosing how many is not yet doing it
			_open_steal(item, n.v, most)
			return
		if verb == "Take":   # 0.63: says so if the pack took fewer
			_take_all(item, n.v, q)
			return
		var cmd := {"type": verb.to_lower(), "item": item, "qty": n.v}
		if q >= 0:
			cmd["q"] = q
		_command(cmd)
		_open_pack())
	var set_n := func(v: int):
		n.v = clampi(v, 1, most)
		count.text = str(n.v)
		deed.text = "%s %d" % [verb, n.v]
	for step in [-10, -1]:
		box.add_child(UI.button(str(step), func(): set_n.call(n.v + step), 56))
	box.add_child(count)
	for step in [1, 10]:
		box.add_child(UI.button("+%d" % step, func(): set_n.call(n.v + step), 56))
	box.add_child(UI.button("All", func(): set_n.call(most), 56))
	sheet.add(box)
	var room_words := ""
	if verb == "Take":
		var room: int = Inventory.room_for(defs, world.pc_entity(), item)
		room_words = (" Your pack has room for %d." % room) if room < most else ""
	sheet.note("Of %d. Tap %s %d when it's right.%s%s" % [most, verb.to_lower(), n.v, room_words, " You'll be asked once more before anything is taken." if verb == "Steal" else ""])
	sheet._rows.move_child(deed, sheet._rows.get_child_count() - 1)
	sheet.fit()


## 0.54.2: the tool slot: each tool carried, Hold or Put away (one at a time). Starting work
## takes up the best one for it anyway; this says which is held, and lets it be chosen.
## 0.58: "" unless handing over `n` of this would leave you without the one you wear or hold
## in its place ("you'd be left without a cloak", "it's the spear in your hand").
func _gives_last_worn(pc, item: String, q: int, n: int) -> String:
	if n <= 0 or _held_mark(pc, item, q) == "":
		return ""
	var have := 0
	for st in pc.inventory:
		if String(st.item) == item and Inventory.grade(st) == q:
			have += int(st.qty)
	if have - n > 0:
		return ""
	var d: Dictionary = defs.get_def("items", item)
	var slot := String(d.get("slot", ""))
	if slot != "":
		for st in pc.inventory:   # another of the slot carried takes its place: nothing left bare
			if String(defs.get_def("items", String(st.item)).get("slot", "")) == slot and not (String(st.item) == item and Inventory.grade(st) == q):
				return ""
		return "you'd be left without your %s" % SLOT_WORDS.get(slot, slot)
	return "it's the %s you have in hand" % String(d.label).to_lower()


const SLOT_WORDS := {"body": "clothes", "cloak": "cloak", "feet": "boots", "hands": "mittens", "head": "cap"}


## 0.84 (folk): whether giving one of this item and grade gives the very one the player wears or
## holds now (the sim's own choice: `_held_mark`), whatever else of its slot is carried: a worn fine
## cloak is, though a plain one is in the pack. Two alike (two clubs, one in hand): one is a spare.
func _worn_or_held(pc, item: String, q: int) -> bool:
	return _held_mark(pc, item, q) != "" and Inventory.count_grade(pc.inventory, item, q) <= 1


func _worn_words(pc, item: String, q: int) -> String:
	return "you're wearing it" if _held_mark(pc, item, q) == " · worn" else "it's in your hand"



func _held_mark(pc, item: String, q := 0) -> String:
	var d: Dictionary = defs.get_def("items", item)
	if Tools.takes_slot(defs, item) and Tools.held(defs, pc) == item and not d.has("weapon"):
		return " · held"   # 0.54.2: in the tool slot
	if d.has("caster") and String(Casting.held(defs, pc).get("item", "")) == item and int(Casting.held(defs, pc).get("q", 0)) == q \
			and Combat.effective_method(world, defs, pc) == "magic":
		return " · in hand"   # 0.58: the staff or idol a Magic stance holds
	if d.has("weapon"):   # 0.42: the one the stance's grip takes up (Arms.hand)
		var h: Dictionary = Arms.hand(defs, pc, String(d.weapon.kind))
		if String(h.get("item", "")) == item and int(h.get("q", 0)) == q:
			return " · in hand"
	if int(d.get("block", 0)) > 0 and String(Arms.shield_held(defs, pc, Combat.effective_method(world, defs, pc)).get("item", "")) == item:
		return " · in the other hand"   # 0.57: by the method fought with now, as the blow is taken
	if "clothing" in d.get("tags", []):
		var slot := String(d.get("slot", ""))
		if slot == "" or (String(Needs.worn(defs, pc).get(slot, "")) == item and int(Needs.worn_grades(defs, pc).get(slot, 0)) == q):
			return " · worn"
	if Pouch.is_pouch(defs, item) and Pouch.worn(defs, pc) == item:   # 0.68: the coin pouch on the belt
		return " · worn"
	if Belt.is_belt(defs, item) and Belt.worn(defs, pc) == item:   # 0.92: the potion belt
		return " · worn"
	if Belt.held_of(defs, pc, item) > 0:   # 0.92: a draught (or a vial) on the belt
		return " · %d on the belt" % Belt.held_of(defs, pc, item)
	return ""


# --- icon rows (0.39, piece U; playtest: "icons that I can tap for more info rather than a
# line of text that says 'wearing a reed cloak'"). Sheet.icons / icon_groups draw them. ---

const Pictures := preload("res://view/pictures.gd")


## An item as one thing in an icon row: its icon, its grade (a glow round the frame), a count,
## its armour and warmth (0.60: shields and flames along the bottom, view/gear_marks.gd); a tap
## reads what it is, the exact numbers first ("Warmth +11, armour 1, good."), then `lead`
## (why it's shown, "Worn over the shoulders..."). `warm` false leaves the flames off (what
## someone not known well wears).
func _item_thing(item: String, q := 0, count := 0, badge := "", lead := "", warm := true, en: Dictionary = {}) -> Dictionary:
	var d: Dictionary = defs.get_def("items", item)
	var arm := maxi(int(d.get("armour", 0)), int(d.get("block", 0)))
	var warmth := roundi(_item_warmth(item, q))
	var ench := {"en": en} if not en.is_empty() else {}   # 0.64: what an enchantment on it adds
	if not ench.is_empty():
		arm += Enchant.armour(defs, ench) if arm > 0 else 0
		warmth += roundi(Enchant.insulation(defs, ench))
	var sums := PackedStringArray()
	if warmth > 0 and warm:
		sums.append("warmth +%d" % warmth)
	if arm > 0:
		sums.append(("armour %d" % arm) + (" (a shield)" if int(d.get("block", 0)) > 0 else ""))
	if not sums.is_empty() and q > 0:
		sums.append(Quality.WORDS[clampi(q, 0, 2)])
	if not sums.is_empty() and not ench.is_empty():
		sums.append(Enchant.mark(defs, String(en.id)))
	var sum := (_cap(", ".join(sums)) + ".") if not sums.is_empty() else ""
	return {"tex": UI.icon(defs, item), "q": q, "count": count, "badge": badge, "abbr": String(d.get("label", item)).left(5), "item": item,
			"armour": arm, "warmth": warmth if warm else 0,
			"title": _cap(Quality.words(defs, item, q)) + _en_mark(ench) + ((" ×%d" % count) if count > 1 else ""),
			"body": ((sum + "\n\n") if sum != "" else "") + ((lead + "\n\n") if lead != "" else "") + _item_words(item, q, en)}


## A person or an animal as one thing: the figure the map draws, red-framed if hostile.
func _figure_thing(e, body := "") -> Dictionary:
	return {"tex": Pictures.figure(world, defs, e), "title": e.name, "body": body, "abbr": String(e.name).left(5),
			"tone": Palette.DANGER if _red(e) else Palette.BORDER}


## 0.83.2: shown in red: hostile to you (Combat.hostile_to), not merely flagged (one of your own
## village out raiding elsewhere is not; map_view.name_colour's rule).
func _red(e) -> bool:
	if e == null or not e.alive:
		return false
	if e.kind != "person":
		return e.hostile
	return Combat.hostile_to(world, world.pc_entity(), e)


## What someone fights with and wears, as icon groups: IN HAND (a weapon's damage in the
## corner), WEARS (the warmest of each place; with `detail`, warmth in the caption and each
## piece's own in its corner), and for the player's own (`mine`) SPARE: clothing only carried.
## 0.59 (playtest: Brida, Yara's partner, a Marrowdale trader who stayed, read "driven out by
## hunger... left hungry, they raid"): `ai.from_far` marks anyone of a far place who is of the
## map now (a refugee, Far._refugee; a trader who stayed, Settling._end_round). The band's warning
## is for a refugee still on the road or in a far band; anyone else is only from there.
func _far_refugee(who) -> bool:
	if not who.ai.has("from_far"):
		return false
	var g = Groups.group_of(world, who)
	if g != null and g.ai.has("far"):
		return true
	var wd = who.ai.get("wandering")
	return wd is Dictionary and String(wd.get("from", "")).begins_with("far:")


func _far_note(who) -> String:
	if not who.ai.has("from_far"):
		return ""
	if _far_refugee(who):
		return "Came up the road from %s, driven out by hunger. Fed and well thought of, their leader might bring them in to settle; left hungry, they raid." % String(who.ai.from_far)
	if who.ai.has("trader"):
		return ""   # (a trader on their round: trader_words says where from)
	return "From %s, beyond the map; of these parts now." % String(who.ai.from_far)


func _gear_groups(e, mine: bool, detail: bool) -> Array:
	var hand := []
	var hand_marks := []   # 0.42: reach, two hands, stun, cleave: the caption says what the corners can't
	var shield_at := ""
	# 0.59 (playtest: "IN HAND · TWO HANDS, CLEAVE, 8 TILES" over an axe and a longbow read as one
	# weapon): the weapon for close up and the one to shoot each under its own caption, with its own
	# marks ("Melee · two hands, cleave", "Ranged · 8 tiles"); a shield, a staff or bare hands as before.
	var by_kind := {}
	for kind in ["melee", "ranged"]:   # 0.42: what the stance's grip takes up (Arms.hand), its badge from the data
		var h: Dictionary = Arms.hand(defs, e, kind)
		if h.is_empty() or String(h.item) == "":
			continue
		var q: int = int(h.q)
		var w: Dictionary = defs.get_def("items", String(h.item)).weapon
		by_kind[kind] = {"things": [_item_thing(String(h.item), q, 0, Arms.badge(w, q), ("In hand for a fight close up: %s." if kind == "melee" else "In hand to throw or shoot: %s.") % Arms.words(w), true, h.get("en", {}))],
				"marks": Arms.marks(w)}
	if by_kind.is_empty() and mine:
		hand.append({"tex": null, "abbr": "fists", "badge": "d4", "title": "Bare hands",
				"body": "Nothing to fight with: fists, d4 a blow. Which weapon is in hand follows the stance: Protect takes up a shield and a spear, Aggressive the heaviest blow, Subdue a club."})
	# 0.57 (playtest: "I have a two-handed axe equipped... the shield icon still shows at the top of
	# my sheet next to the weapon"): the shield is In hand only while the way they fight now leaves
	# a hand for it (Arms.shield_held, the very test the blow is taken with: beside a one-handed
	# weapon, or a bolt); else it is only carried, among the spare things, and says why.
	var method: String = Combat.effective_method(world, defs, e)
	if method == "magic":   # 0.58: the staff or idol a Magic stance holds (Casting.held: a staff takes both hands)
		var f: Dictionary = Casting.held(defs, e)
		if not f.is_empty():
			hand.append(_item_thing(String(f.item), int(f.q), 0, "%d%%" % roundi(float(f.mult) * 100.0),
					"In hand to cast through: %s costs %d%% of its price. %s" % [String(defs.get_def("spells", String(f.spell)).label), roundi(float(f.mult) * 100.0),
					"Both hands: no shield with it." if int(f.hands) == 2 else "One hand: a shield counts beside it."]))
			if int(f.hands) == 2 and not "two hands" in hand_marks:
				hand_marks.append("two hands")
	var held_sh: Dictionary = Arms.shield_held(defs, e, method)
	var carried_sh: Dictionary = Arms.shield(defs, e)
	var wear := []
	if not held_sh.is_empty():
		shield_at = String(held_sh.item)
		var blk := int(held_sh.block)
		hand.append(_item_thing(shield_at, 0, 0, "",
				("In the other hand: armour %d against every blow." % blk) + (" A bolt is thrown with one hand." if method == "magic" else ""), true, held_sh.get("en", {})))
	var on: Dictionary = Needs.worn(defs, e)
	var on_q: Dictionary = Needs.worn_grades(defs, e)
	var on_st: Dictionary = Needs.worn_stacks(defs, e)   # 0.64: the very stacks worn (an enchantment on one counts: Warding's armour, Warmth-weave's warmth)
	# 0.63 (playtest: "armour 3 but there are four armor icons across my gear"): what is worn and
	# held adds up past Arms.ARMOUR_MAX before the cap, so the sheet says so where the sum shows.
	var raw_armour := int(held_sh.get("block", 0)) if not held_sh.is_empty() else 0
	for slot in on:
		if slot == "":
			var best := 0
			for it in on[slot]:
				best = maxi(best, int(defs.get_def("items", String(it)).get("armour", 0)))
			raw_armour += best
		else:
			raw_armour += int(defs.get_def("items", String(on[slot])).get("armour", 0)) + (Enchant.armour(defs, on_st[slot]) if on_st.has(slot) else 0)
	var over_cap := raw_armour > Arms.ARMOUR_MAX
	var cap_note := (" Armour counts to %d at most: you have %d on." % [Arms.ARMOUR_MAX, raw_armour]) if over_cap and mine else ""
	for slot in ["body", "cloak", "head", "feet", "hands"]:   # 0.42: the head (an iron cap); 0.57: boots, mittens
		if on.has(slot):
			var it := String(on[slot])
			var q := int(on_q.get(slot, 0))
			var st_on: Dictionary = on_st.get(slot, {})
			if String(st_on.get("item", "")) == it:
				q = int(st_on.get("q", 0))
			var en_on: Dictionary = Inventory.en_of(st_on)
			var arm := int(defs.get_def("items", it).get("armour", 0)) + Enchant.armour(defs, st_on)
			wear.append(_item_thing(it, q, 0, "",   # 0.60: shields and flames, not "a1" / "+10" in the corner
					"Worn %s: %s.%s" % [{"body": "on the body", "cloak": "over the shoulders (one cloak at a time)", "head": "on the head", "feet": "on the feet", "hands": "on the hands"}[slot],
					"chosen to wear (Pack & Storage: Equip)" if not Needs.chosen(e, slot).is_empty() else "the warmest carried for it",
					((" Armour %d against every blow." % arm) + cap_note) if arm > 0 else ""], detail, en_on))
	for it in on.get("", []):
		wear.append(_item_thing(String(it), 0, 0, "", "Worn.", detail))
	for slot in SlotArt.slots(defs):   # 0.68: a place with nothing worn, its outline (tap: what goes there)
		if not slot in ["melee", "ranged", "shield", "tool", "pouch", "belt"] and not on.has(slot):
			wear.append(_empty_thing(slot))
	var warmth := int(Needs.carried_property(defs, e, "insulation"))
	var armour: int = Combat.armour_of(defs, e)   # 0.42: worn by slot, and the shield when a hand is free
	var cold: bool = warmth < int(defs.config.person.get("winter_insulation", 10.0))
	var wear_word := "Wears"
	if detail and not wear.is_empty():
		wear_word = "Wears · warmth +%d%s" % [warmth, ((", armour %d (%d on: %d is the most)" % [armour, raw_armour, Arms.ARMOUR_MAX]) if over_cap and armour >= Arms.ARMOUR_MAX else ", armour %d" % armour) if armour > 0 else ""]
	var tool := []   # 0.54.2: the tool slot
	var th := Tools.held(defs, e)
	if th != "":
		var tq := 0   # 0.60: its grade shows as a glow (the best of it carried; it was always shown plain)
		var ten: Dictionary = {}   # 0.64: a Tireless one carried
		for st in e.inventory:
			if String(st.item) == th:
				tq = maxi(tq, Inventory.grade(st))
				if st.has("en") and ten.is_empty():
					ten = st.en
		tool.append(_item_thing(th, tq, 0, "", "The tool held: work it helps goes at its pace. One at a time; starting work takes up the best one carried for it.", true, ten))
	else:
		tool.append(_empty_thing("tool"))   # 0.68
	var purse := []   # 0.68: the coin pouch (systems/pouch.gd), the coin in it in the corner
	var pw := Pouch.worn(defs, e)
	if pw != "":
		purse.append(_item_thing(pw, 0, 0, "%d/%d" % [Pouch.held_count(defs, e), Pouch.size_of(defs, pw)], "Worn on the belt: holds %d coin, %d in it now. Coin in it is never put away by itself." % [Pouch.size_of(defs, pw), Pouch.held_count(defs, e)]))
	elif not Pouch.pouches(defs).is_empty():
		purse.append(_empty_thing("pouch"))
	var bw := Belt.worn(defs, e)   # 0.92: the potion belt, the potions on it in the corner
	if bw != "":
		purse.append(_item_thing(bw, 0, 0, "%d/%d" % [Belt.held_count(defs, e), Belt.size_of(defs, bw)], "Worn: holds %d potion%s, %d on it now. Drunk from the belt in a fight without losing the round; a vial on it coats the blade as the fight starts." % [Belt.size_of(defs, bw), "" if Belt.size_of(defs, bw) == 1 else "s", Belt.held_count(defs, e)]))
	elif not Belt.belts(defs).is_empty():
		purse.append(_empty_thing("belt"))
	if not mine and by_kind.is_empty() and hand.is_empty():   # (yours says "Bare hands" already)
		hand.append(_empty_thing("melee"))
	var mh: Dictionary = Arms.hand(defs, e, "melee")
	if carried_sh.is_empty() and not Arms.bare(e, "shield") and Arms.hands(mh.get("weapon", {})) < 2:   # (no shield carried, and a hand free for one: never beside a two-handed axe)
		hand.append(_empty_thing("shield"))
	var groups := []
	for kind in ["melee", "ranged"]:
		if by_kind.has(kind):
			var marks: Array = by_kind[kind].marks
			var things: Array = by_kind[kind].things
			if kind == "melee" or not by_kind.has("melee"):
				things = things + hand   # (a shield or a staff beside the weapon in hand)
				hand = []
				marks = marks + hand_marks.filter(func(mk): return not mk in by_kind[kind].marks)
			groups.append({"word": ("Melee" if kind == "melee" else "Ranged") + ((" · " + ", ".join(marks)) if not marks.is_empty() else ""), "things": things, "hand": true})
	if not hand.is_empty():
		groups.append({"word": "In hand" + ((" · " + ", ".join(hand_marks)) if not hand_marks.is_empty() else ""), "things": hand, "hand": true})
	if not by_kind.has("ranged"):   # 0.68: nothing to shoot, its outline beside the hands
		groups.append({"word": "Ranged", "things": [_empty_thing("ranged")], "hand": true})
	return groups + [
		{"word": "Tool", "things": tool},
		{"word": "Pouch", "things": purse},
		{"word": wear_word, "things": wear, "colour": Palette.HEARTH if detail and cold else Palette.MUTED},
	]


## 0.68: an empty slot as a thing for the gear strip: its outline, muted, its card what goes there.
func _empty_thing(slot: String) -> Dictionary:
	return {"tex": SlotArt.picture(defs, slot), "title": "%s: empty" % _cap(SlotArt.role(slot)), "body": SlotArt.card(defs, slot, func(p): return _recipe_line(p)),
			"abbr": "", "tone": Palette.BORDER, "bg": Palette.PANEL, "empty": slot}


## 0.42: the Stance sheet's line for a method: the weapon the grip takes up and the shield
## beside it, or what they'd fight with instead.
## 0.96: what a method fights with, in words (the Stance sheet's ready-made cards; it was the method rows'):
## the weapon its grip takes up and the shield, a bolt for Magic, and what's drawn at arm's length.
func _method_armed(e, id: String) -> String:
	var d: Dictionary = defs.get_def("methods", id)
	var kind: String = d.get("needs_weapon_kind", "melee")
	var armed := _hand_words(e, kind, d)   # 0.42: the weapon the stance's grip takes up, and the shield
	if kind == "magic":  # slice 4: the method's weapon is the best bolt spell known
		var bolt := Magic.bolt_weapon(defs, e)
		armed = ("with %s (%s, %d tiles; every bolt %s)" % [defs.get_def("spells", String(bolt.spell)).label.to_lower(), String(bolt.damage), int(bolt.range), Magic.cost_words(defs, String(bolt.spell))]) if not bolt.is_empty() \
				else "no bolt spell known: fights %s instead" % _stance_label("methods", String(d.get("fallback", "melee")))
	if not bool(d.get("in_melee", true)):   # 0.43: what's drawn when a foe is at arm's length
		armed += ". At arm's length: " + _hand_words(e, "melee", defs.get_def("methods", "melee"))
	return _cap(armed) + "."


func _hand_words(e, kind: String, method_def: Dictionary) -> String:
	var h: Dictionary = Arms.hand(defs, e, kind)
	if h.is_empty() or (kind == "melee" and String(h.item) == ""):
		var sh := Arms.shield(defs, e)
		if kind == "melee":
			return "unarmed (d4)" + ((", the %s in the other hand" % String(defs.get_def("items", String(sh.item)).label).to_lower()) if not sh.is_empty() else "")
		return "no %s weapon: fights %s instead" % [kind, _stance_label("methods", String(method_def.get("fallback", "melee")))]
	var out := "with the %s (%s)" % [String(defs.get_def("items", String(h.item)).label).to_lower(), ", ".join([Arms.badge(h.weapon, int(h.q))] + Arms.marks(h.weapon))]
	if String(h.shield) != "":
		out += " and the %s" % String(defs.get_def("items", String(h.shield)).label).to_lower()
	return out


## A piece's own warmth: its insulation, +1 a grade when it's worn in a place (Needs.carried_property).
func _item_warmth(item: String, q: int) -> float:
	var d: Dictionary = defs.get_def("items", item)
	var v := float(d.get("properties", {}).get("insulation", 0.0))
	return v + (Needs.GRADE_INSULATION * q if v > 0.0 and String(d.get("slot", "")) != "" else 0.0)


## A line of words under the icons when what's worn is too thin for winter: the one thing
## the old sentence said that a picture can't.
func _too_thin(e) -> String:
	if Needs.carried_property(defs, e, "insulation") >= float(defs.config.person.get("winter_insulation", 10.0)):
		return ""
	return "Too little to wear for winter." if not Needs.worn(defs, e).is_empty() else "Wearing nothing to speak of: too little for winter."


## The word over someone's head for an event (0.11). The player's own deeds are toasted
## already; theirs show as damage numbers and the like. 0.80: on the fight's screen only those
## passed as big float (`MapView.hush`): kills, critical blows, flight, a formation's moments.
func _float_event(ev: Dictionary) -> void:
	var who: Array = ev.get("who", [])
	if who.is_empty():
		return
	var actor: int = int(who[0])
	var d: Dictionary = ev.data
	var mine: bool = actor == world.pc
	_sound_event(ev, mine)
	match ev.kind:
		"made":
			if mine:
				return
			map_view.float_text(actor, ", ".join(Quality.made_bits(defs, d)), Palette.GOOD)
		"stored":
			if not mine:
				map_view.float_text(actor, "Stores %s" % defs.count_words(String(d.get("item", "")), int(d.get("qty", 0))))
		"took":
			if not mine:
				map_view.float_text(actor, "Takes %s" % defs.count_words(String(d.get("item", "")), int(d.get("qty", 0))))
		"satisfied":
			if not mine:
				var need: String = String(d.get("need", ""))
				var well_from := String(d.get("from", ""))   # 0.94: at a well, "Drinks from the well"
				map_view.float_text(actor, ("Drinks from the %s" % EventText.drank_from(defs, well_from) if well_from != "" and defs.has("structures", well_from) else "Drinks") if defs.get_def("needs", need).get("satisfied_by", "") == "hydration" else "Eats")
		"fed_fire":
			if not mine:
				map_view.float_text(actor, "Feeds the fire", Palette.HEARTH)
		"shared_kill":   # 1.1 (hf_share_kill): over the hunter, the player too
			map_view.float_text(actor, "Brings home the %s" % EventText._animal(defs, d), Palette.GOOD)
		"pet_called":   # 0.72: a starving pet at its keeper (its own sound, from its data)
			map_view.float_text(actor, Pets.sound(defs, String(d.get("animal", ""))), Palette.HEARTH)
		# 0.40: what villagers do that isn't a yield or a piece of work (work already floats its
		# own words as it starts: "Tending the field", "Feeding goats") says so too
		"tamed_animal", "tame_failed":
			if not mine:
				var beast := String(defs.get_def("animals", String(d.get("animal", ""))).get("label", "animal")).to_lower()
				map_view.float_text(actor, ("Tamed the %s!" % beast) if ev.kind == "tamed_animal" else "The %s won't come" % beast, Palette.GOOD if ev.kind == "tamed_animal" else Palette.HEARTH)
		"planned", "built":
			if not mine:
				var thing := String(defs.get_def("structures", String(d.get("type", ""))).get("label", "something")).to_lower()
				if d.has("mend") or d.has("clear"):   # 0.47: a mend or a clearing laid (systems/wear.gd)
					map_view.float_text(actor, ("Mending the %s" if d.has("mend") else "Clearing the %s") % thing, Palette.ON_MAP)
				elif d.has("from"):   # 0.46: a hut raised to a stone house
					map_view.float_text(actor, ("Raising a %s" if ev.kind == "planned" else "Raised the %s") % thing, Palette.GOOD if ev.kind == "built" else Palette.ON_MAP)
				else:
					map_view.float_text(actor, ("Plans a %s" if ev.kind == "planned" else "Built the %s") % thing, Palette.GOOD if ev.kind == "built" else Palette.ON_MAP)
		"delivered":
			if not mine:
				map_view.float_text(actor, "Brings materials")
		"handed":   # 0.43
			if not mine:
				map_view.float_text(actor, "+%s for you" % defs.count_words(String(d.get("item", "")), int(d.get("qty", 0))), Palette.GOOD)
		"dressed":   # 0.96 (playtest: "maybe drop the wraps up warm notification"): changing clothes and armour says nothing
			pass
		"lit":
			if not mine:
				map_view.float_text(actor, "Lights a %s" % String(defs.get_def("items", String(d.get("item", ""))).get("label", "light")).to_lower(), Palette.HEARTH)
		"feast":
			if int(d.get("host", -1)) != world.pc and world.entities.has(int(d.get("host", -1))):
				map_view.float_text(int(d.host), "A feast!", Palette.GOOD)
		"worshipped":   # 0.60: the day of prayer kept (systems/worship.gd); 0.85: a line to their own god (Gods.prayer_line)
			for wid in ev.get("who", []):
				if int(wid) != world.pc and world.entities.has(int(wid)):
					map_view.float_text(int(wid), Gods.prayer_line(world, defs, world.entities[int(wid)]), Palette.GOOD)
					break
		"prayed":   # 0.85: a prayer alone at a shrine (0.87; was a chapel), a villager's (yours is said as you rise: _night_tick)
			if not mine and world.entities.has(actor):
				map_view.float_text(actor, Gods.prayer_line(world, defs, world.entities[actor]), Palette.GOOD)
		"given_food":   # [giver, asker]
			if not mine:
				map_view.float_text(actor, "Shares food", Palette.GOOD)
		"fell_asleep":
			if not mine:
				map_view.float_text(actor, "Zzz")
		"attacked":
			if who.size() > 1 and bool(d.get("parried", false)):   # 0.95: a blow in hand parried (over the one who turned it)
				map_view.float_text(int(who[1]), "Parried", Palette.GOOD)
			elif who.size() > 1 and bool(d.get("blocked", false)):   # 0.95: a shot taken on a shield
				map_view.float_text(int(who[1]), "Blocked", Palette.GOOD)
			elif who.size() > 1 and bool(d.get("missed", false)):   # 0.54.2: a shot that missed
				map_view.float_text(int(who[1]), "Missed", Palette.HEARTH)
			elif who.size() > 1 and bool(d.get("riposte", false)):   # 0.95: the free blow after a parry
				map_view.float_text(int(who[1]), "Riposte -%d" % int(d.get("damage", 0)), Palette.DANGER)
			elif who.size() > 1 and bool(d.get("critical", false)):   # 0.80: a critical blow is a big moment (it floats in a fight)
				map_view.float_text(int(who[1]), "Crit! -%d" % int(d.get("damage", 0)), Palette.DANGER, false, true)
			elif who.size() > 1:
				map_view.float_text(int(who[1]), ("Burns -%d" if bool(d.get("burn", false)) else "-%d") % int(d.get("damage", 0)), Palette.DANGER)
			if who.size() > 1 and not bool(d.get("missed", false)) and world.entities.has(actor):   # 0.95: a sung weapon's blow glints green-gold
				if Oaksong.SUNG_ARMS.has(String(Arms.hand(defs, world.entities[actor], "melee").get("item", ""))):
					map_view.sung_glint(int(who[1]))
		"spell_stun":   # 0.82: a modifier's stun
			if who.size() > 1:
				map_view.float_text(int(who[1]), "Reeling", Palette.HEARTH)
		"spell_haste":   # 0.82: a modifier's quick feet
			map_view.float_text(actor, "Quick feet", Palette.GOOD)
		"ally_joined":
			map_view.float_text(actor, "Defending %s" % (world.entities[int(who[1])].name if who.size() > 1 and world.entities.has(int(who[1])) else "them"), Palette.GOOD)
		"engaged":
			if not mine:
				var prey = world.entities.get(int(d.get("target", -1)))
				if String(d.get("victim_animal", "")) != "" and prey != null and not prey.hostile:   # 0.96: going after game is hunting, not a fight
					map_view.float_text(actor, "Hunting")
				else:
					map_view.float_text(actor, "Attacks!", Palette.DANGER)
		"fled":
			map_view.float_text(actor, "Runs!", Palette.HEARTH, false, true)   # (0.80: flight is a big moment: it floats in a fight)
		"got_away":   # 0.61: over the hunter (the quarry is out of reach, likely off the screen)
			map_view.float_text(actor, "Got away", Palette.HEARTH, false, true)
		"charged":   # 0.50.3: a hurt boar comes for whoever hurt it
			map_view.float_text(actor, "Charges!", Palette.DANGER, false, true)
		"took_up":   # 0.43: a sling put by at arm's length, a club for a spent bolt
			map_view.float_text(actor, EventText.took_up_short(defs, d), Palette.HEARTH)
		"gave_ground":
			map_view.float_text(actor, "Gives ground", Palette.HEARTH)
		"covered":   # 0.44
			map_view.float_text(actor, "Covers %s" % (world.entities[int(who[1])].name if who.size() > 1 and world.entities.has(int(who[1])) else "them"), Palette.GOOD)
		"held_back":
			map_view.float_text(actor, "Waits for the others", Palette.HEARTH)
		"holds_line":   # 0.79: once a fight, as they first hold their place in a shield wall or a ring
			map_view.float_text(actor, "Holding the line", Palette.HEARTH, false, true)   # (0.80: a formation's moments float in a fight)
		"went_in":   # 0.79: once a fight, as the formation lets those who go in hard go
			map_view.float_text(actor, "Charges!", Palette.DANGER, false, true)
		"morale_broke":
			map_view.float_text(actor, "Panics", Palette.HEARTH, false, true)   # (0.80: a nerve broken is flight)
		"rallied":   # 0.45
			map_view.float_text(actor, "Steadies", Palette.GOOD)
		"roused":   # 0.45
			map_view.float_text(actor, "Wake up!", Palette.HEARTH)
		"killed":   # 0.67.1: the fallen aren't drawn while the fight goes on: it floats over whoever struck it
			if who.size() > 1:
				var v = world.entities.get(int(who[1]))
				map_view.float_text(actor, "Slays %s" % (EventText.who_words(world, int(who[1])) if v != null else "them"), Palette.DANGER if v != null and v.kind == "person" else Palette.GOOD, false, true)
		"fell_ill":
			map_view.float_text(actor, "Fell ill", Palette.HEARTH)
		"recovered":
			map_view.float_text(actor, "Recovered", Palette.GOOD)
		"treated":
			map_view.float_text(actor, "Treated", Palette.GOOD)
		"dosed":   # 0.46
			map_view.float_text(actor, "+%s" % String(defs.get_def("items", String(d.get("item", ""))).get("label", "a remedy")).to_lower(), Palette.GOOD)
		"took_apart":   # 0.46
			map_view.float_text(actor, "Takes apart %s" % String(defs.get_def("items", String(d.get("item", ""))).get("label", "a thing")).to_lower(), Palette.TEXT)
		"poison_struck":   # 0.46
			map_view.float_text(actor, "Poisoned", Palette.DANGER)
		"learned":
			map_view.float_text(actor, "Learned %s" % defs.get_def("skills", d.get("skill", "")).label.to_lower(), Palette.GOOD)
		"cast":
			map_view.float_text(actor, defs.get_def("spells", d.get("spell", "")).get("label", "A spell"), Color("c8a0ff"))
		"drained":  # dark magic (slice 6): the symptom shows; the cause doesn't
			if not mine:
				map_view.float_text(actor, "Feels %s" % Dark.symptom_words(defs, String(d.get("need", ""))), Palette.HEARTH)
		"witnessed_dark":
			if not mine:
				map_view.float_text(actor, "Saw that", Palette.DANGER)
		"suspects":
			if not mine and who.size() > 1 and world.entities.has(int(who[1])):
				map_view.float_text(actor, "Wary of %s" % world.entities[int(who[1])].name, Palette.DANGER)
		"reply":
			if who.size() > 0 and not mine:
				if d.get("about", "") == "call" and who.size() > 1 and world.entities.has(int(who[1])):
					var caller: String = world.entities[int(who[1])].name
					map_view.float_text(actor, ("Coming to %s" % caller) if d.get("kind", "") == "agreed" else ("Ignores %s" % caller), Palette.GOOD if d.get("kind", "") == "agreed" else Palette.HEARTH)
				else:
					map_view.float_text(actor, String(d.get("kind", "")).capitalize(), Palette.GOOD if d.get("kind", "") in ["agreed", "paid"] else Palette.HEARTH)
		"offered":
			map_view.float_text(actor, "Has an offer", Palette.GOOD)
		"offer_declined", "offer_lapsed":
			if who.size() > 1:
				map_view.float_text(int(who[1]), "Shrugs", Palette.HEARTH)
		"promise_broken":
			map_view.float_text(actor, "Let them down", Palette.DANGER)
		"task_given":
			if who.size() > 1:
				map_view.float_text(int(who[1]), "Set to %s" % defs.get_def("processes", d.get("process", "")).label.to_lower(), Palette.HEARTH)


func _open_build_list() -> void:
	_stop_time()
	sheet.open("Plan a building")
	_do_tabs("build")
	_build_rows(false)
	sheet.fit()


## The Build tab's rows: paths, then each building you could lay out here and now as a compact
## row ([picture] name [beds][warmth] time, what it needs under it), then what stands that could be
## raised; what can't be built is folded in three (0.65, playtest: like Craft's "Can't make yet"):
## "Can't build here" (no water for a bridge, out of season for a planting), "Not enough
## materials" (known, its materials not all at hand: laying out the plan still works, the
## materials come later), "Don't know how yet" (the skill not yet had for a plan known). A plan not
## known at all isn't listed (0.40; the playtest kept it so in 0.68: "hidden").
## Returns how many could be built now.
func _build_rows(_now := false) -> int:
	var Plans = load("res://sim/systems/plans.gd")
	var pc := world.pc_entity()
	var ready := []
	var here := []    # [id, why]
	var short := []
	var unknown := []
	for id in defs.listed("structures"):
		var d: Dictionary = defs.get_def("structures", id)
		if not d.has("build") or bool(d.get("grave", false)):   # 0.45: a grave is raised over someone (tap them)
			continue
		if _crafted_structure(d):
			continue   # 0.99.1 (the designer: "chest should be in craft, not build"): Craft lists it
		if int(d.get("god_shrine", 0)) > 1:
			continue   # 0.81: a shrine and a temple are raised from what stands (Raise), not laid fresh
		if int(d.get("god_shrine", 0)) == 1 and Gods.of(pc) == "":
			here.append([id, "You follow no god: choose one on your Character sheet first."])
			continue
		if d.has("bridge"):
			# 0.44 (playtest: "If bridge isn't on the list of buildings it should be"): a bridge is
			# always on the list, greyed with why while its plan is unknown or there's no water near
			var why := _bridge_refusal(id)
			if why != "":
				if Plans.needs_plan(defs, id) and not Plans.knows(pc, id) or Plans.place_refusal(defs, pc, id) != "":
					unknown.append(id)
				else:
					here.append([id, why])
				continue
		elif Plans.needs_plan(defs, id) and not Plans.knows(pc, id):
			continue   # 0.40 (playtest: "make me go exploring"), kept in 0.68 (playtest: "hidden"): a plan not known isn't listed
		if Plans.place_refusal(defs, pc, id) != "":
			unknown.append(id)   # 0.35: not the skill yet
			continue
		if d.has("grows"):   # 0.54: a planting: where and when it takes (systems/saplings.gd)
			var swhy := Building.season_refusal(world, defs, id)
			if swhy != "":
				here.append([id, swhy])
				continue
		if _at_hand(_inputs(d)):
			ready.append(id)
		else:
			short.append(id)
	if _path_rows():   # 0.53: paths first (the toggle to lay as you walk is the row most used), then the buildings
		sheet.heading("Buildings")
	for id in ready:
		_build_row(id, true, "")
	_raise_rows()   # 0.46: what stands at home that could be raised to its better kind
	if not short.is_empty():
		sheet.begin_fold("Not enough materials (%d)" % short.size(), "plans:short", false, true)
		for id in short:
			_build_row(id, true, "")
		sheet.end_fold()
	if not here.is_empty():
		sheet.begin_fold("Can't build here (%d)" % here.size(), "plans:here", false, true)
		for p in here:
			_build_row(String(p[0]), false, String(p[1]))
		sheet.end_fold()
	if not unknown.is_empty():
		sheet.begin_fold("Don't know how yet (%d)" % unknown.size(), "plans", false, true)
		for id in unknown:
			var d: Dictionary = defs.get_def("structures", id)
			var kwhy: String = Knowledge.unknown_words(defs, Knowledge.structure_key(id)) if Plans.needs_plan(defs, id) and not Plans.knows(pc, id) else ""   # 0.68: how it's learned
			_build_row(id, false, kwhy if kwhy != "" else (_bridge_refusal(id) if d.has("bridge") else Plans.place_refusal(defs, pc, id)))
		sheet.end_fold()
	sheet.more("Other buildings come from plans", "Plans", "Other buildings are raised from plans: learned from someone who knows one, read from a written plan, or worked out beside one standing. The wilds hold some.")   # 0.40; 0.43: held for
	return ready.size()


## 0.65: one building's compact row: [picture] "Storehouse" [beds][warmth] "12hr", what it still
## needs under it (red when not at hand), what it is for in the held card.
func _build_row(id: String, ok: bool, why: String) -> void:
	var d: Dictionary = defs.get_def("structures", id)
	var type: String = id
	var need := _inputs(d)
	var what := Buildings.purpose(defs, id)   # 0.40: held, the row says what it is for
	var mats := Building.materials_words(defs, need) if not need.is_empty() else "No materials"
	var have := _at_hand(need)
	var sub := why if why != "" else "%s%s; %s of work." % ["Needs " if not need.is_empty() else "", mats, _duration(int(d.build.labour_hours * 60))]
	if why == "" and d.has("grows"):
		sub += " On %s, in %s; %s in %d days." % [Building._ground_words(defs, d.build.get("on", [])),
				Words.or_list(PackedStringArray(d.build.get("seasons", []))), String(defs.get_def("terrain", String(d.grows.into)).get("label", "")).to_lower(), int(d.grows.days)]
	var spec := {"icon": Pictures.of(defs, "structure:" + String(id)), "words": String(d.label) + _runs_words(id),
			"time": _duration(int(d.build.labour_hours * 60)), "chips": ItemChips.structure(defs, id), "enabled": ok,
			"sub": sub, "more": what,
			"act": func():
				sheet.close()
				_stop_placing()
				_placing = type
				if d.has("bridge"):   # 0.44
					hud.toast("Tap the water to bridge, or the bank to cross from: the span shows bank to bank (up to %d tiles). You can move it before you confirm." % int(d.bridge.max_span), Palette.TEXT, 8.0, PLACING_TOAST)
					return
				hud.toast("Tap where the %s should stand (its top-left corner). You can move it before you confirm." % d.label.to_lower(), Palette.TEXT, 8.0, PLACING_TOAST)}
	if ok and not need.is_empty():
		# 0.66.1 (playtest: "replace the words 'Needs 24 poles and 24 thatch' with icons and numbers
		# inside the button: [Storehouse] Storehouse [pole]24 (red) [thatch]24 (red)"): what it
		# takes, in the row, a picture and how many of each; red where what's at hand falls short
		spec["chips"] = spec.chips + _material_chips(need)
	sheet.compact(spec)


## 0.66.1: a build's materials as chips, [picture] how many, red for each not all at hand (0.96: green at hand)
## (carried, or in the store beside you, as _at_hand counts them).
func _material_chips(need: Dictionary) -> Array:
	var pc := world.pc_entity()
	var store = Commands.store_near(world, defs, pc.pos)
	var out := []
	for item in need:
		var have: int = Inventory.count(pc.inventory, item) + (Inventory.count(store.storage, item) if store != null else 0)
		var c := {"icon": UI.icon(defs, String(item)), "text": str(int(need[item])), "tone": "bad" if have < int(need[item]) else "good"}   # 0.96: what's at hand green
		if have < int(need[item]):
			c["missing"] = String(item)   # 0.82: the checks find what's short by it
		out.append(c)
	return out


## 0.62 (playtest: "Need vertical palisades, at the moment I can only build them horizontally"): a
## kind with a turned twin (data `turned`: the palisade and palisade_ns) says which way it runs,
## " · east-west" or " · north-south", by its footprint; any other kind, nothing.
func _runs_words(id: String) -> String:
	var d: Dictionary = defs.get_def("structures", id)
	var paired: bool = d.has("turned") or defs.listed("structures").any(func(o): return String(defs.get_def("structures", o).get("turned", "")) == id)
	if not paired:
		return ""
	return " · east-west" if int(d.footprint[0]) >= int(d.footprint[1]) else " · north-south"


## 0.53 (systems/paths.gd): the Build tab's paths. Each kind that can be laid: a tile where you
## stand (Wait runs it, as any job), and "Lay ... as I walk", a toggle: every tile you step onto
## that would take it is laid as you go (the step waits a quarter hour on it). Standing on a laid
## path, taking it up. Paths are their own layer: under a building, or a building on one.
func _path_rows() -> bool:
	var pc := world.pc_entity()
	var c: Dictionary = Paths.cfg(defs)
	if c.laid.is_empty() or pc.pos == null:
		return false
	var paving := String(pc.ai.get("pave", ""))
	# 0.82 (the designer: "Make 'Raise what stands' and Paths collapsible"): a fold, open while a
	# path is being laid as you walk (its row is how it stops)
	sheet.begin_fold("Paths (%d)" % c.laid.size(), "build:paths", paving != "")
	for kind in c.laid:
		var d: Dictionary = defs.get_def("paths", kind)
		var k: String = kind
		var need := {}
		for inp in d.lay.inputs:
			need[inp.item] = int(inp.qty)
		var cost := "%s a tile; %s of work" % [Building.materials_words(defs, need) if not need.is_empty() else "No materials", _duration(int(d.lay.labour_minutes))]
		var stages := []
		var why := Paths.start_refusal(world, defs, pc, k, true, stages)   # 0.74: a tree, stump or bush in the way is cleared first
		if not stages.is_empty() and why == "":
			var csecs := 0
			for pid in stages:
				csecs += Work.labour_seconds(defs, pc, pid)
			cost = "%s first (%s), then lay it (%s%s)" % [_clearing_words(stages), _duration(csecs / 60), _duration(int(d.lay.labour_minutes)), "" if need.is_empty() else ", " + Building.materials_words(defs, need)]
		var sung: bool = why == "" and Paths.sings_way(world, defs, pc, k, pc.pos)   # 0.96: an oaksinger sings the trees aside
		if sung:
			cost = "Sing the trees aside first (%s; no wood comes of it, and nothing is felled), then lay it (%s)" % [_duration(Paths.song_seconds(defs, pc, k) / 60), _duration(int(d.lay.labour_minutes))]
		var going: bool = (pc.action != null and pc.action.type == "lay_path" and String(pc.action.path) == k and Vector2i(int(pc.action.at[0]), int(pc.action.at[1])) == pc.pos) \
				or (_laying_tile(pc) and String(pc.ai.get("pave", "")) == k)
		if going:
			why = ""
			cost = "Under way: carry on where you left off"
		# 0.82 (the designer: Build's "Needs 1 stone (have 0)" as icons and numbers): what a tile takes as
		# chips, red and marked where short; the words of it only in the card a hold shows
		var mats := _material_chips(need)
		var short_of: bool = mats.any(func(x): return x.has("missing"))
		if sung or (Oaksong.knows(pc) and d.has("looks")):   # 0.96: the sung way's mark (a young tree: Oaksinging's picture)
			mats = mats + [{"icon": Pictures.of(defs, "structure:young_tree"), "text": "sung" if sung else "sings", "tone": "good" if sung else "", "sung": 1}]
		var lay := {"icon": Pictures.of(defs, "path:" + k), "words": "%s here" % d.label, "time": _duration(int(d.lay.labour_minutes)), "chips": mats,
				"enabled": why == "", "sub": why if why != "" else cost + ".", "more": _path_words(k), "title": "%s here" % d.label,
				"act": func():
					if _command({"type": "lay_path", "path": k}):
						sheet.close()
						_begin()}
		if why.begins_with("Needs ") and short_of:
			lay["why"] = ""
		sheet.compact(lay)
		var on := paving == k
		var lack := Paths.lacking(world, defs, pc, k)
		var walk_words := ("Laying %s as I walk: on" if on else "Lay %s as I walk") % EventText._a_path(defs, k)
		var walk := {"icon": Pictures.of(defs, "path:" + k), "words": walk_words, "chips": [] if on else mats, "enabled": on or lack == "", "title": walk_words, "more": _path_words(k),
				"sub": "Tap to stop." if on else (lack if lack != "" else ("Every tile you step onto that would take it; %s. Trees, stumps, and bushes in the way are sung aside, no felling and no wood from them (twice the work)." % cost.to_lower()) if Oaksong.knows(pc) and d.has("looks") else ("Every tile you step onto that would take it; %s." % cost.to_lower())),
				"act": func():
					if _command({"type": "pave", "path": "" if on else k}):
						hud.toast(("Laying %s as you walk: hold the pad, and each step waits on the work." % EventText._a_path(defs, k)) if not on else "No more paths laid as you walk.", Palette.TEXT, 4.0)
					_open_build_list()}
		if lack.begins_with("Needs ") and short_of:
			walk["why"] = ""
		sheet.compact(walk)
		# 0.93 (the designer: "Plan a path as I walk"): plans behind you for the household to lay
		var planning := String(pc.ai.get("plan_pave", "")) == k
		var pwhy: String = Paths.plan_refusal(world, pc)
		var plan_words := ("Planning %s as I walk: on" if planning else "Plan %s as I walk") % EventText._a_path(defs, k)
		sheet.compact({"icon": Pictures.of(defs, "path:" + k), "words": plan_words, "enabled": planning or pwhy == "", "title": plan_words, "more": _path_words(k),
				"chips": _path_plan_chips(k),
				"sub": "Tap to stop." if planning else (pwhy if pwhy != "" else "Every tile you step onto is planned: your household lays them when it has the hands (and the stone, for stone)."),
				"act": func():
					if _command({"type": "plan_pave", "path": "" if planning else k}):
						hud.toast(("Planning %s as you walk: your household will lay it." % EventText._a_path(defs, k)) if not planning else "No more paths planned as you walk.", Palette.TEXT, 4.0)
					_open_build_list()})
	if world.path_plans.has(Paths.index(world, pc.pos)):   # 0.93: a planned tile underfoot
		sheet.action("Take the plan off here", "Planned: %s. Your household won't lay it." % Paths.label(defs, String(world.path_plans[Paths.index(world, pc.pos)])).to_lower(), true, func():
			if _command({"type": "unplan_path"}):
				_open_build_list(), "", Pictures.stat("do"))
	var here := Paths.at(world, pc.pos)
	if here != "" and defs.get_def("paths", here).has("lay"):
		var tw := Paths.take_up_refusal(world, defs, pc, pc.pos)
		# 0.93 (the designer: its icon was the bag): the spade in its mound (`stat:do`, make_ui_icons' _stat_do), not "take"'s pack
		sheet.action("Take up the %s here" % Paths.label(defs, here).to_lower(), tw if tw != "" else "Half its materials back; any building on it stands.", tw == "", func():
			if _command({"type": "take_up_path"}):
				_open_build_list(), "", Pictures.stat("do"))
	sheet.end_fold()
	return true


## 0.93: the tiles of `kind` planned and not yet laid, as a chip (its picture and the count), or none.
func _path_plan_chips(kind: String) -> Array:
	var n := 0
	for i in world.path_plans:
		if String(world.path_plans[i]) == kind:
			n += 1
	return [] if n == 0 else [{"icon": Pictures.of(defs, "path:" + kind), "text": str(n), "tone": ""}]


## 0.74: what clearing a tile for a path takes, in words: "Fell the trees and grub out the stumps".
func _clearing_words(stages: Array) -> String:
	var bits := PackedStringArray()
	for pid in stages:
		bits.append(String(defs.get_def("processes", String(pid)).get("label", pid)))
	return _cap(Words.and_list(bits).to_lower())


## What a path is for, held (the row's long press), from the data.
func _path_words(kind: String) -> String:
	var d: Dictionary = defs.get_def("paths", kind)
	var c: float = float(d.move_cost)
	return "%s: walking on it takes %d%% of the time open ground does (the map's roads: 80%%). Villagers lay earth paths between the buildings of home when nothing else wants doing; feet wear their own where they walk often (a trodden path, 90%%), which the grass takes back once left." % [String(d.label), roundi(c * 100.0)] \
			+ (" You know Oaksinging, so you sing the trees aside for it instead: nothing is felled, no wood comes of it, and it takes twice the work. Your village's oaksingers do the same." if d.has("looks") and Oaksong.knows(world.pc_entity()) else "")   # 0.96


## 0.46: the Build tab's "Raise what stands": each building at home that has a better kind (a
## hut to a stone house), what raising it takes or why not yet; one being raised, how it stands.
func _raise_rows() -> void:
	var pc := world.pc_entity()
	var home := Places.home_area(world, pc)
	if home.size == Vector2i.ZERO:
		return
	var list: Array = Places.in_area(world, home).filter(func(s): return Upgrades.target(defs, String(s.type)) != "" and not Graves.is_grave(defs, s))
	var spans := {}   # 0.57: a bridge is raised a span at a time: one row a span
	list = list.filter(func(s):
		if not s.has("span"):
			return true
		if spans.has(int(s.span)):
			return false
		spans[int(s.span)] = true
		return true)
	if list.is_empty():
		return
	# 0.61 (playtest: "Hut → stone house" twice and the bridge three times, no telling which is
	# which): each row says where it stands from you, nearest first.
	var far := {}
	for s in list:
		far[int(s.id)] = _tiles_from(pc, s)
	list.sort_custom(func(a, b): return far[int(a.id)] < far[int(b.id)] or (far[int(a.id)] == far[int(b.id)] and int(a.id) < int(b.id)))
	# 0.82 (the designer: "Make 'Raise what stands'... collapsible"; "Build: ... missing inputs as
	# icon + number (red) inside the button... instead of 'Needs 1 stone (have 0)'"): a fold, a
	# compact row each: [what it becomes] "Hut → stone house", its time, what it takes as chips (red
	# where what's at hand falls short), where it stands as the row's second line
	sheet.begin_fold("Raise what stands (%d)" % list.size(), "build:raise")
	for s in list:
		var to := Upgrades.target(defs, String(s.type))
		var label := String(defs.get_def("structures", String(s.type)).label).to_lower()
		var tl := String(defs.get_def("structures", to).label).to_lower()
		var where := Places.bearing_words(home, Vector2i(int(s.pos[0]), int(s.pos[1])))
		var at := _where_from(pc, s, int(far[int(s.id)]))
		var pl = Upgrades.plan_on(world, int(s.id))
		var pic := Pictures.of(defs, "structure:" + to)
		if pl != null:
			var miss: Dictionary = Building.missing(defs, pl)
			sheet.compact({"icon": pic, "words": "%s → %s" % [_cap(label), tl], "text": "%s → %s: under way · %s" % [_cap(label), tl, at], "time": _duration(int(Building.hours_left(defs, pl) * 60.0)),
					"chips": _plan_chips(pc, pl), "enabled": false, "note": "Under way · %s" % at, "note_colour": Palette.NOTE,
					"sub": "The %s%s, to a %s: %s; %s of work left." % [label, where, tl, ("still needs " + Building.materials_words(defs, miss)) if not miss.is_empty() else "everything is brought",
							_duration(int(Building.hours_left(defs, pl) * 60.0))], "title": "%s → %s: under way" % [_cap(label), tl]})
			continue
		var why: String = Upgrades.refusal(world, defs, pc, s)
		var sid := int(s.id)
		var need: Dictionary = Upgrades.inputs(defs, String(s.type), to)
		var mats := _material_chips(need)
		var short_of: bool = mats.any(func(x): return x.has("missing"))
		# (where it stands is the second line, and in the button's text for the card and checks; why
		# not instead, unless it is only what's short: the red chips say that)
		var said_why := why != "" and not (why.begins_with("Needs ") and short_of)
		var spec := {"icon": pic, "words": "%s → %s" % [_cap(label), tl], "text": "%s → %s · %s" % [_cap(label), tl, at], "time": _duration(int(Upgrades.labour_hours(defs, String(s.type), to) * 60.0)),
				"chips": mats, "enabled": why == "", "note": Sheet.short_why(why) if said_why else _cap(at),
				"note_colour": Palette.WHY if said_why else Palette.NOTE,
				"sub": ("The %s%s. Needs %s; %s of work. It stands and is used until it's done." % [label, where, Upgrades.needs_words(defs, s),
						_duration(int(Upgrades.labour_hours(defs, String(s.type), to) * 60.0))]) if why == "" else why,
				"more": Buildings.purpose(defs, to), "title": "%s → %s · %s" % [_cap(label), tl, at],
				"act": func():
					if _command({"type": "upgrade", "structure": sid}):
						hud.toast("A %s planned over the %s. Bring %s." % [tl, label, Upgrades.needs_words(defs, s)], Palette.GOOD, 7.0)
					_open_build_list()}
		sheet.compact(spec)
	sheet.end_fold()


## 0.61: how far a structure stands from `e`, in tiles (to the nearest of its footprint).
func _tiles_from(e, s: Dictionary) -> int:
	if e.pos == null:
		return 0
	var fp: Array = defs.get_def("structures", String(s.type)).get("footprint", [1, 1])
	var r := Rect2i(int(s.pos[0]), int(s.pos[1]), int(fp[0]), int(fp[1]))
	var nx := clampi(e.pos.x, r.position.x, r.end.x - 1)
	var ny := clampi(e.pos.y, r.position.y, r.end.y - 1)
	return maxi(absi(e.pos.x - nx), absi(e.pos.y - ny))


## 0.61: where a structure stands from `e`, `d` tiles off: "here", "beside you", "12 tiles north-east".
func _where_from(e, s: Dictionary, d: int) -> String:
	if d == 0:
		return "here"
	if d <= 1:
		return "beside you"
	var fp: Array = defs.get_def("structures", String(s.type)).get("footprint", [1, 1])
	var mid := Vector2i(int(s.pos[0]) + int(fp[0]) / 2, int(s.pos[1]) + int(fp[1]) / 2)
	return "%d tiles %s" % [d, Places.bearing(Rect2i(e.pos, Vector2i.ONE), mid)]


## 0.44: why the player can't lay a bridge of `type` now ("" if they can): its plan unknown
## (and where it is found), too little skill, or no water to bridge in sight.
const BRIDGE_SIGHT := 10
func _bridge_refusal(type: String) -> String:
	var Plans = load("res://sim/systems/plans.gd")
	var pc := world.pc_entity()
	var d: Dictionary = defs.get_def("structures", type)
	if Plans.needs_plan(defs, type) and not Plans.knows(pc, type):
		var found := PackedStringArray()
		for sid in defs.listed("structures"):
			for f in defs.get_def("structures", sid).get("finds", []):
				if type in f.get("plans", []) and not String(defs.get_def("structures", sid).label).to_lower() in found:
					found.append(String(defs.get_def("structures", sid).label).to_lower())
		var where := (" Its plan is to be found at the %s, or learned from someone who knows it." % " or the ".join(found)) if not found.is_empty() else " Learn its plan from someone who knows it."
		return "You don't know how a %s is built.%s" % [String(d.label).to_lower(), where]
	var skill := String(Plans.place_refusal(defs, pc, type))
	if skill != "":
		return skill
	if not Bridges.any_near(world, defs, type, pc.pos, BRIDGE_SIGHT):
		if Bridges.ford_near(world, pc.pos, BRIDGE_SIGHT):   # 0.72.1: a ford here: its stones first (systems/fords.gd)
			return Bridges.FORD_WHY
		return "No water to bridge near here: stand by a stream (a %s spans up to %d tiles, bank to bank)." % [String(d.label).to_lower(), int(d.bridge.max_span)]
	return ""


## 0.40: whether `need` (item -> qty) is all in the pack and any store beside you.
func _at_hand(need: Dictionary) -> bool:
	var pc := world.pc_entity()
	var store = Commands.store_near(world, defs, pc.pos)
	for item in need:
		var have: int = Inventory.count(pc.inventory, item) + (Inventory.count(store.storage, item) if store != null else 0)
		if have < int(need[item]):
			return false
	return true


func _inputs(d: Dictionary) -> Dictionary:
	var out := {}
	for inp in d.get("build", {}).get("inputs", []):
		out[inp.item] = inp.qty
	return out


func _sorted_stacks(stacks: Array) -> Array:
	var out := stacks.duplicate()
	# 0.62.1: ties broken by the id, then the grade (a fine longbow and a longbow swapped places on a redraw)
	out.sort_custom(func(a, b):
		var la := String(defs.get_def("items", a.item).label)
		var lb := String(defs.get_def("items", b.item).label)
		if la != lb:
			return la < lb
		if String(a.item) != String(b.item):
			return String(a.item) < String(b.item)
		return Inventory.grade(a) > Inventory.grade(b))
	return out


## 0.53: " · nearly rotten" (or going off) on a trade line: what spoils is worth less.
func _fresh_word(st: Dictionary) -> String:
	var fresh := Spoilage.freshness(defs, st)
	if fresh < 0.0 or fresh >= 0.66:
		return ""
	return " · going off" if fresh >= 0.33 else " · nearly rotten"


## The same for a seller's line: the first stack of it that would go.
func _fresh_key_word(lists: Array, key: String) -> String:
	if Trade.is_animal(key):
		return ""
	for src in lists:
		for st in src:
			if String(st.item) == Inventory.key_item(key) and int(st.get("q", 0)) == Inventory.key_grade(key):
				return _fresh_word(st)
	return ""


func _stack_words(st: Dictionary) -> String:
	var fresh := Spoilage.freshness(defs, st)
	var state := ""
	if fresh >= 0.0:
		state = " · fresh" if fresh >= 0.66 else (" · going off" if fresh >= 0.33 else " · nearly rotten")
	var q: int = Inventory.grade(st)  # 0.30: "Fine spear ×1"
	var en := _en_mark(st)   # 0.64: " (warded)"
	if Calligraphy.is_writing(String(st.item)) and Inventory.plan_of(st) != "":   # 0.68: "Plan: stone bridge ×1" (0.69.1: "Scroll: firebolt ×1")
		return "%s ×%d" % [Calligraphy.label(defs, Inventory.plan_of(st)), int(st.qty)]
	return "%s%s ×%d%s" % [defs.get_def("items", st.item).label if q <= 0 else _cap(Quality.words(defs, st.item, q)), en, st.qty, state]


## 0.64: an enchanted stack's mark in its row: " (warded)", " (warmth-woven, 3 days)" when it is fading.
func _en_mark(st: Dictionary) -> String:
	if not st.has("en"):
		return ""
	var n := Enchant.days_left(world, st.en)
	return " (%s%s)" % [Enchant.mark(defs, String(st.en.id)), (", %d day%s left" % [n, "" if n == 1 else "s"]) if n <= 3 else ""]


## 0.64: the `en` a row's command names: the stack's enchantment, or "" (the plain ones only).
func _en_id(st: Dictionary) -> String:
	return String(st.en.id) if st.has("en") else ""


## 0.85 (the designer: "Stoking the forge offers charcoal only when charcoal is carried... keep
## charcoal for smelting"): a row for each fuel the fire takes (firewood, charcoal: every item with
## a `fuel` property, the plainest first), each saying how long one burns here and what it is good
## for, greyed with "you carry none" when there is none. It used to be one row for the fuel
## `Fire.next_fuel` would burn first (charcoal before firewood), so a smith stoking the forge spent
## the charcoal a smelt wants. Returns how many can be put on now.
## 0.65 (phase 2): [firewood] "Add firewood" [hourglass] 3hr (red "Out" when it is) [firewood]x5
func _fuel_rows(pc, f, back: Callable) -> int:
	var fd: Dictionary = defs.get_def("structures", f.type)
	var only := String(fd.burns.get("fuel", ""))   # 0.77: a standing lantern takes charcoal only
	var state := "Burning: about %s left." % _duration(int(Fire.hours_left(defs, f, world) * 60.0)) if Fire.lit(f) else "Out. It needs fuel to warm you or to cook on."
	if Fire.lit(f) and Fire.rate(world, defs, f) < float(fd.burns.fuel_per_hour):   # 0.91.1: a forge nobody works at
		state = "Banked down: about %s left, burning slowly till someone works at it." % _duration(int(Fire.hours_left(defs, f, world) * 60.0))
	var burn := {"id": "time", "text": _duration(int(Fire.hours_left(defs, f, world) * 60.0)), "tone": ""} if Fire.lit(f) else {"id": "time", "text": "Out", "tone": "bad"}
	var n := 0
	var fid: int = int(f.id)
	for item in fuel_items(only):
		var carried := Inventory.count(pc.inventory, item)
		# 0.94 (the designer: "let me add firewood to a hut fire using firewood in the hut storage"): with
		# none carried, a store of home beside you (the hut's own first: Fire.store_for) gives it
		var pile = Fire.store_at_hand(world, defs, pc, f, item) if carried <= 0 else null   # (0.99.1: a pile on the ground beside you too)
		var stored: int = Inventory.count(pile.storage, item) if pile != null else 0
		var have := carried + stored
		var word := String(defs.get_def("items", item).get("label", item)).to_lower()
		var good := _fuel_good_for(item, f, only)
		var gist := _fuel_gist(item, only)   # (the row's second line, short; the card has it all)
		var store_word := ("the pile" if pile != null and bool(defs.get_def("structures", String(pile.type)).get("loose", false)) else ("the %s's store" % String(defs.get_def("structures", String(pile.type)).get("label", "store")).to_lower())) if pile != null else ""
		n += 1 if have > 0 else 0
		var fuel: String = item
		var cmd := {"type": "feed_fire", "qty": 1, "fire": fid, "item": fuel}
		if pile != null:
			cmd["from"] = int(pile.id)
		sheet.compact({"icon": UI.icon(defs, item), "words": "Add %s" % word, "chips": [burn, {"icon": UI.icon(defs, item), "text": "×%d" % have, "tone": "" if have > 0 else "bad"}],
				"enabled": have > 0, "note": (("From %s · " % store_word) + gist.to_lower() if stored > 0 else gist) if have > 0 else "You carry none · " + gist.to_lower(), "note_colour": Palette.NOTE if have > 0 else Palette.WHY, "note_why": have <= 0,
				"sub": ("%s You carry %d %s. %s" % [state, carried, word, good]) if carried > 0 else ("%s You carry no %s: it comes from %s beside you (%d there). %s" % [state, word, store_word, stored, good] if stored > 0 else "%s You carry no %s. %s" % [state, word, good]),
				"act": func():
					_command(cmd)
					back.call()})
	return n


## 0.85: the fuels a fire takes, the plainest first (the least burning a unit: firewood, then
## charcoal); `only`, a lamp's one fuel. Fixed by the data.
func fuel_items(only := "") -> Array:
	var out := []
	for id in defs.ids("items"):
		var per := float(defs.get_def("items", id).get("properties", {}).get("fuel", 0.0))
		if per > 0.0 and (only == "" or id == only):
			out.append([per, String(id)])
	out.sort_custom(func(a, b): return a[0] < b[0] or (a[0] == b[0] and a[1] < b[1]))
	return out.map(func(x): return x[1])


## 0.85: the row's second line: "The everyday fuel" / "Keep it for: smelt iron".
func _fuel_gist(item: String, only: String) -> String:
	var all := fuel_items(only)
	if all.find(item) <= 0:
		return "The everyday fuel" if all.size() > 1 or only == "" else "The only fuel it takes"
	var uses := _fuel_uses(item)
	return ("Keep it for: %s" % uses[0]) if not uses.is_empty() else "Burns longer"


## 0.85: the crafts that take a fuel in, the hungriest for it first ("smelt iron", then "brew
## charcoal draught"): what it is worth keeping for.
func _fuel_uses(item: String) -> Array:
	var uses := []
	for pid in defs.listed("processes"):
		var pd: Dictionary = defs.get_def("processes", pid)
		if String(pd.get("kind", "")) != "craft":
			continue
		for i in pd.get("inputs", []):
			if String(i.item) == item:
				uses.append([int(i.qty), String(pd.label).to_lower()])
	uses.sort_custom(func(a, b): return a[0] > b[0])
	return uses.map(func(u): return u[1])


## 0.85: what one of a fuel does on this fire, and what else wants it: "One burns about 4hr here.
## The everyday fuel: warmth and cooking." / "One burns about 8hr here, longer than firewood, but
## smelting iron and a charcoal draught want it: keep it for those."
func _fuel_good_for(item: String, f, only: String) -> String:
	var per := float(defs.get_def("items", item).get("properties", {}).get("fuel", 0.0))
	var rate := maxf(0.0001, float(defs.get_def("structures", f.type).burns.get("fuel_per_hour", 0.25)))
	var lasts := "One burns about %s here." % _duration(int(per / rate * 60.0))
	var all := fuel_items(only)
	if all.find(item) <= 0:
		return lasts + (" The everyday fuel: warmth and cooking." if all.size() > 1 or only == "" else "")
	var uses := _fuel_uses(item)
	var plain := String(defs.get_def("items", String(all[0])).get("label", "firewood")).to_lower()
	if uses.is_empty():
		return lasts + " It burns longer than %s." % plain
	return lasts + " It burns longer than %s, but %s want%s it: keep it for %s." % [plain, Work.list_words(uses.slice(0, 2)), "s" if uses.size() == 1 else "", "that" if uses.size() == 1 else "those"]


func _is_structure(id) -> bool:
	for s in world.structures:
		if s.id == int(id):
			return true
	return false


# --- menu: export, import, wipe --------------------------------------------------------

func _open_menu() -> void:
	_stop_time()
	if _in_arena():   # 0.66: the real world's menu waits until the Arena is left
		arena.open_pause()
		return
	if _in_dream():   # 0.84 (dream): the dream's own: back to it, or wake
		dream_ui.open_pause()
		return
	_refresh_menu()
	menu.say("", Palette.MUTED)
	menu.show()


func _refresh_menu() -> void:
	var pc := world.pc_entity()
	var cal: Dictionary = defs.config.calendar
	# 0.46 (playtest: "The world / Year 103 - Garrick of the homestead, save #10948"): one line;
	# the save's size and the data's fingerprint are a tap on it away.
	var saved := "loaded" if store.last_bytes == 0 else "%.1f KB written in %.1f ms" % [store.last_bytes / 1024.0, store.last_write_ms]
	var village := _home_name()   # 0.51: the village the player lives in (none: "of no village")
	var world_text := "Year %d · %s of %s · save #%d" % [Clock.year(world.time, cal), pc.name, village if village != "" else "no village", world.save_seq]
	var parts := PackedStringArray()
	var counts := defs.counts()
	for k in counts:
		parts.append("%d %s" % [counts[k], k])
	menu.show_info(world_text, "Save %s.\n%s\nfingerprint %s · %s" % [saved, ", ".join(parts), defs.fingerprint.substr(0, 12), version])
	menu.name_story(pc.name)
	menu.name_home(village)
	menu.show_leave_home(Atlas.on(world) and Atlas.home_key(world) != "")   # 0.79
	menu.show_trial(trial)   # 0.98 (npe_switch)
	var here := String(world.map.place_at(pc.pos).get("label", ""))
	menu.show_where("%s · %s%s" % [pc.name, _date_words(), (" · " + here) if here != "" else ""])
	var g = Groups.group_of(world, pc)  # slice 6
	menu.name_lead(g.name if g != null and not Trip.is_trip(g) else ("Your band" if _leading_out(pc) or not Defend.aid_for(world, pc).is_empty() else ""))   # (0.67: a trip's band is under Talk → Band; 0.79: out with one, its orders)
	menu.name_news(int(pc.ai.get("news_unread", 0)))   # 0.38
	menu.name_faith(Gods.of(pc))   # 0.97


func _export() -> void:
	store.flush()
	var paths := Export.write(world, defs, version, ["user://exports", OS.get_system_dir(OS.SYSTEM_DIR_DOWNLOADS)], store.frozen_docs(world))   # 0.79: every map of the world
	if paths.is_empty():
		menu.say("Export failed: nowhere would take the file.", Palette.DANGER)
	else:
		menu.say(_export_words(paths), Palette.GOOD)


## 0.46 (playtest: "make the export message shorter"): where it went, in a few words; the
## file's whole path pushed the menu past the screen.
func _export_words(paths: Array) -> String:
	var downloads := OS.get_system_dir(OS.SYSTEM_DIR_DOWNLOADS)
	var last := String(paths[-1])
	if downloads != "" and last.begins_with(downloads):
		return "Exported to Downloads: %s" % last.get_file()
	return "Exported: %s" % last.get_file()


func _import() -> void:
	if not DisplayServer.has_feature(DisplayServer.FEATURE_NATIVE_DIALOG_FILE):
		menu.say("No file picker on this device.", Palette.TEXT)
		return
	# Android's picker filters by MIME type, and phones disagree about .json; show all.
	var filters := PackedStringArray() if OS.has_feature("android") else PackedStringArray(["*.json"])
	var err := DisplayServer.file_dialog_show("Import a world", OS.get_system_dir(OS.SYSTEM_DIR_DOWNLOADS), "", false,
			DisplayServer.FILE_DIALOG_MODE_OPEN_FILE, filters, _on_import_picked)
	if err != OK:
		menu.say("Couldn't open the file picker: %s" % error_string(err), Palette.DANGER)


func _on_import_picked(ok: bool, paths: PackedStringArray, _filter: int) -> void:
	if not ok or paths.is_empty():
		return
	var r := Store.read_world_file(paths[0], defs)
	if r.world == null:
		menu.say.call_deferred("Can't import that file: %s" % r.error, Palette.DANGER)
		return
	_pending_import = r.world
	_pending_import_maps = r.get("maps", {})   # 0.79: the file's other maps
	_pending_import_file = paths[0].get_file()
	_confirm_import.call_deferred(r.world)


func _confirm_import(w: World) -> void:
	_confirm("Replace the world?", "Replace this world with the one in the file?\n\n%s\n%s, day %d\n\nThe current world is backed up on the phone first." % [ _pending_import_file, w.pc_entity().name, Clock.day(w.time) + 1], "Replace it", _do_import)


func _do_import() -> void:
	store.flush()
	var backup := Export.text(world, defs, version, store.frozen_docs(world))
	var w := _pending_import
	w.record("imported", [], {"file": _pending_import_file}, true)
	store.imported_maps = _pending_import_maps
	_pending_import_maps = {}
	var err := store.replace_with(w, world, defs, version, backup)
	if err != OK:
		menu.say("Import failed: %s. The world is unchanged." % error_string(err), Palette.DANGER)
		return
	_replace_world(w)
	menu.say("Imported. The old world is backed up.", Palette.GOOD)


# --- 0.98 (npe_switch): "Try as a new player" ---------------------------------------------------
# The designer: put the current world aside, run a true first start (title, new world, character,
# dream, first-time cards) as often as wanted, then go back to it unchanged; each test run's logs
# kept apart. The files are sim/save/trial.gd's (renames only, journalled, finished on the next start
# if the app is killed mid-way). After a switch the game starts again from its first scene
# (`_restart`), so a trial begins exactly as a first launch does: no world on disk, the title, the
# new-world screens, the dream's offer, every card and hint unseen (they live in the world); and the
# real world comes back as any start opens it. Menu: "Try as a new player" (again, from a trial: the
# trial is put aside, the kept world untouched), and in a trial "Back to my world"; the title and a
# trial's Begin again sheet (its death) offer it too.
# Ties and cost: the boot's own first-launch path and new-world flow, the Store's atomic renames and
# flush, the one confirm card (`_confirm`), the menu's world card. Cost: nothing while playing (one
# bool); a switch is a save, a few renames, a log copy, and a start.
const TRY_WORDS := "Try as a new player"
const BACK_WORDS := "Back to my world"
var trial := false          # a trial start is being played (the real world kept aside)
var _from_boot := false     # started by the loading screen (view/boot.gd): started again the same way
signal restarted(next: Node)   # (the checks: the game that took this one's place)


func _confirm_try() -> void:
	_stop_time()
	if _in_arena() or _in_dream() or not _cross.is_empty():
		return
	menu.hide()
	var words := ("This trial is put aside with its logs (the newest five are kept), and a fresh first start begins: the title, a new world, a new character, the dream, and every first-time card. Your own world stays kept, unchanged: %s, from the menu, the title, or the end of a life." % BACK_WORDS) if trial \
			else ("Your world is put aside and kept safe, unchanged, and the game starts as it would on a new phone: the title, a new world, a new character, the dream, and every first-time card. Try it as often as you like; your world comes back with %s, from the menu, the title, or the end of a life." % BACK_WORDS)
	_confirm(TRY_WORDS + "?", words, "Start fresh", func(): _switch_trial("begin"))


func _confirm_back() -> void:
	_stop_time()
	if _in_arena() or _in_dream() or not _cross.is_empty():
		return
	menu.hide()
	_confirm(BACK_WORDS + "?", "This trial is put aside with its logs, and your own world opens exactly as you left it.", "Go back", func(): _switch_trial("back"))


func _on_title_back() -> void:
	_switch_trial("back")


## Saves and lets go of the world in play, makes the switch, and starts the game again. On a refusal
## nothing has moved and play goes on (a toast says why).
func _switch_trial(op: String) -> void:
	if _in_arena() or _in_dream() or not _cross.is_empty() or new_world != null or _creating != null:
		if hud != null:
			hud.toast("Finish what is under way first.", Palette.MUTED)
		return
	_stop_time()
	if store.snapshotting():
		store.finish_snapshot()   # (an autosave under way is finished whole, not let go)
	if world != null and dirty and not _saves_held:
		_save_now()
	store.flush()
	var held := _saves_held
	_saves_held = true   # nothing more is written into a folder being moved
	var why: String = Trial.begin(store.dir) if op == "begin" else Trial.back(store.dir)
	if why != "":
		if not Trial.pending(store.dir):
			_saves_held = held
		print("TRIAL: %s refused: %s" % [op, why])
		if hud != null:
			hud.toast(why, Palette.DANGER, 6.0)
		return
	print("TRIAL: %s" % ("a fresh first start begins; the real world is kept in %s" % Trial.base_of(store.dir).path_join(Trial.KEPT) if op == "begin" else "back to the real world; the trial is kept in %s" % Trial.base_of(store.dir).path_join(Trial.TRIALS)))
	_restart()


## The game started again from its first scene (the loading screen, or main itself under the checks),
## this one let go. The screen's session memories go too (folds opened, the obituaries' filter), as on
## a first launch; the player's settings (sound and the rest) are theirs and stay.
func _restart() -> void:
	Sheet._open_folds.clear()
	HistoryScreens.only_yours = false
	HistoryScreens.query = ""
	set_process(false)
	var next: Node = load("res://view/boot.tscn" if _from_boot else "res://view/main.tscn").instantiate()
	var tree := get_tree()
	tree.root.add_child.call_deferred(next)
	if _from_boot:
		tree.set_deferred("current_scene", next)
	if is_instance_valid(boot):
		boot.queue_free()
	if is_instance_valid(title):
		title.queue_free()
	restarted.emit(next)
	queue_free()


## 0.98 (wipe_removed): no menu button calls this any more; the checks still do (twice, as the
## two taps the button took), to found a world afresh through the new-world screens.
var _wipe_armed := false

func _wipe() -> void:
	if not _wipe_armed:
		_wipe_armed = true
		return
	_wipe_armed = false
	var moved := store.wipe()
	if moved == "":
		menu.say("Couldn't move the world aside; nothing changed.", Palette.DANGER)
		return
	# 0.51: the new-world flow, not an instant world as it comes. The old world stays in memory
	# (unsaved: it has been moved aside) until the flow founds the next.
	_saves_held = true
	_wiped_to = moved
	menu.hide()
	_open_new_world(true)


## How many of the latest events (the waking, a death) still need announcing after a sleep.
func _wake_events() -> int:
	var n := 0
	for i in range(world.events.size() - 1, -1, -1):
		var k: String = world.events[i].kind
		if k == "died":
			n = world.events.size() - i
			break
		if k == "woke" or k == "fell_asleep" or k == "collapsed":
			break
	return n


func _woke_message() -> String:
	var pc := world.pc_entity()
	var at := "%02d:%02d" % [Clock.hour(world.time), Clock.minute(world.time)]
	for i in range(world.events.size() - 1, -1, -1):
		var ev: Dictionary = world.events[i]
		if ev.kind == "woke":
			match ev.data.reason:
				"rested":
					return "%s woke rested at %s." % [pc.name, at]
				"slept_long":
					return "%s woke at %s, still tired." % [pc.name, at]
				"woken":   # 0.45: shaken or shouted awake (systems/rouse.gd)
					var by = world.entities.get(int(ev.data.get("by", -1)))
					return "%s woke at %s: %s%s." % [pc.name, at, ("%s woke you" % by.name) if by != null else "someone woke you", ", shouting of danger" if bool(ev.data.get("danger", false)) else ""]
				"fight":
					return "%s woke at %s to a fight." % [pc.name, at]
				"nap":   # 0.59 (playtest: "Yara woke at 15:21: ."): a nap that ran its time
					return "%s woke from a nap at %s." % [pc.name, at]
				"raid":   # 0.59: raiders at the store (Raids)
					return "%s woke at %s to raiders." % [pc.name, at]
				_:
					var st := EventText.stage_label(defs, String(ev.data.reason), String(ev.data.get("stage", ""))).to_lower()
					return ("%s woke at %s: %s." % [pc.name, at, st]) if st != "" else "%s woke at %s." % [pc.name, at]   # 0.59: never "woke at 15:21: ."
		if ev.kind == "died":
			return ""
	return "%s woke at %s." % [pc.name, at]


## Swaps in a different world (import, wipe): the map is redrawn for it.
func _replace_world(w: World) -> void:
	if w != world:
		_drop_run()
	world = w
	dirty = false
	_stop_time()
	hud.clear_history()   # 0.72: the bell's list was the other world's
	_seen_events = world.events.size()
	_purged_seen = world.events_purged
	hud._death.hide()
	hud.hold_button.disabled = false
	if not world.pc_entity().alive:
		_show_death()
	map_view.queue_free()
	map_view = MapView.new()
	add_child(map_view)
	move_child(map_view, 0)
	map_view.setup(world, defs)
	map_view.tapped.connect(_on_map_tapped)
	minimap.set_world(world)   # 0.50.1: it held the old world (drawn, and kept in memory: the phone ran short)
	_skills_of = -1      # 0.51: a new world's character is counted afresh (its id may be the old one's)
	_season_seen = ""    # ...and its season isn't announced as if it had turned
	_season_due = ""
	_sky_seen = ""
	_sight_cache = []
	_last_morning = ""
	_refresh_menu()


# --- errors and checks -----------------------------------------------------------------

func _show_fatal(heading: String, detail: String) -> void:
	var layer := CanvasLayer.new()
	add_child(layer)
	var root := Control.new()
	root.theme = UI.make()
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	layer.add_child(root)
	var bg := ColorRect.new()
	bg.color = Palette.BG
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.add_child(bg)
	var box := VBoxContainer.new()
	box.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	box.offset_left = 16
	box.offset_right = -16
	box.offset_top = 16 + _safe_insets().x
	box.offset_bottom = -16
	root.add_child(box)
	box.add_child(UI.label("Foreverhome", 28, Palette.HEARTH))
	box.add_child(UI.label(heading, 20, Palette.DANGER))
	var text := RichTextLabel.new()
	text.size_flags_vertical = Control.SIZE_EXPAND_FILL
	text.selection_enabled = true
	text.add_theme_color_override("default_color", Palette.TEXT)
	text.add_theme_font_size_override("normal_font_size", UI.px(13))
	text.text = detail
	box.add_child(text)
	printerr("%s\n%s" % [heading, detail])


## A "--name value" argument after "--" on the command line (used by tests), else the default.
func _arg(name: String, default: String) -> String:
	var a := OS.get_cmdline_user_args()
	var i := a.find(name)
	return a[i + 1] if i >= 0 and i + 1 < a.size() else default


func _self_check() -> void:
	var d := Defs.new()
	var ok := d.load_dir("res://data")
	if ok:
		print("SELF-CHECK OK %s fingerprint %s" % [JSON.stringify(d.counts()), d.fingerprint])
	else:
		print("SELF-CHECK FAILED\n" + "\n".join(d.errors))
	get_tree().quit(0 if ok else 1)


# --- looking at a tile from afar (0.12, playtest: "is that a mine-able rock or a grey blob monster?") ---

## A long press on the map: what the ground gives, what stands there, who that is, how far.
func _open_inspect(tile: Vector2i) -> void:
	if not world.map.in_bounds(tile):
		return
	var grave = world.structure_at(tile)
	if grave != null and Graves.is_grave(defs, grave):   # 0.45: a hold on a grave says who lies there too
		_open_grave(grave)
		return
	if grave != null and Graves.is_marker(defs, grave):   # 0.96: and on a burial ground's marker, its sheet
		_open_ground_marker(grave)
		return
	var pc := world.pc_entity()
	_stop_time()
	var t: Dictionary = defs.get_def("terrain", world.map.terrain_at(tile))
	var dist: int = maxi(absi(tile.x - pc.pos.x), absi(tile.y - pc.pos.y))
	sheet.open("%s · %d tile%s away" % [t.label, dist, "" if dist == 1 else "s"])
	var who = map_view.entity_at(tile)
	if who != null and map_view.together_with(who).size() > 1:
		_open_which(who)
		return
	if who != null:
		if who.kind == "animal":
			var ad: Dictionary = defs.get_def("animals", who.animal)
			var kept: bool = who.owner != -1
			var feral: bool = Feral.is_feral(who)   # 0.48
			sheet.note("%s%s: %s." % [("%s, %s" % [who.name, EventText._an(String(ad.label).to_lower())]) if who.ai.has("named") else ad.label, (" (kept by %s)" % world.entities[who.owner].name) if kept and world.entities.has(who.owner) else "",
					"hostile: it attacks when it's hungry" if who.hostile else ("someone's animal" if kept else ("gone wild, nobody's: carry what it eats and it comes to you; tame it and lead it home" if feral else ("wary: it runs from people, and turns on whoever corners it" if bool(ad.get("at_bay", false)) else "wary: it runs from people")))], Palette.DANGER if who.hostile else Palette.TEXT, Pictures.figure(world, defs, who))
		else:
			var doing := map_view._doing_words(who)
			var home_of: String = (" of " + Places.label(world, Places.home_id(world, who))) if Places.home_id(world, who) != "" else ""   # 0.45: "of the Hollowoak band", not "of Group:270"
			var folk := _people_words(who)   # the peoples: "Mog, an orc of Eastmere"
			sheet.note("%s%s%s." % [who.name, (folk + home_of) if folk != "" else ("," + home_of if home_of != "" else ""),
					(": " + doing.to_lower()) if doing != "" else ""], Palette.DANGER if _red(who) else Palette.TEXT, Pictures.figure(world, defs, who))
			if who.ai.has("raid") and Combat.raid_kin(world, pc, who) and String(who.ai.raid.get("stage", "")) == "going":   # 0.83.2: one of yours, out raiding elsewhere
				sheet.note("Out raiding %s." % Places.label(world, String(who.ai.raid.get("place", ""))), Palette.MUTED)
			if who.kind == "child":   # 0.84: safe until grown, a bed their only want
				sheet.chip_line(_child_chips(who))
				sheet.note(_child_care_words(who), Palette.GOOD if who.bed != null else Palette.HEARTH)
			sheet.icon_groups(_gear_groups(who, false, false))   # 0.39: what can be seen of them from here
			_magic_row(who)   # 0.69.1: and the workings on them and their gear (the sparkle shows it to anyone)
			if who.kind == "person" and who.ai.has("trader"):  # slice 7: a trader from beyond the map
				sheet.note(EventText.trader_words(world, defs, who), Palette.HEARTH)
		if who.kind == "person" and who.alive and dist > 1:
			sheet.action("Call %s over" % who.name, "They come if they think well enough of you.", true, func():
				_command({"type": "call", "target": who.id})
				sheet.close())
		else:
			sheet.note("Tap them on the map to deal with them.")
	var path_here := Paths.at(world, tile)   # 0.53: a path is the ground's own layer, under whatever stands on it
	if path_here != "":
		var pd: Dictionary = defs.get_def("paths", path_here)
		sheet.note("%s: walking on it takes %d%% of the time open ground does.%s" % [String(pd.label), roundi(float(pd.move_cost) * 100.0),
				" Worn by feet: left alone, the grass takes it back." if pd.has("wear") else ""], Palette.TEXT, Pictures.of(defs, "path:" + path_here))
	var s = world.structure_at(tile)
	if s == null:
		s = Rafts.hull_over(world, defs, tile)   # 0.82: a longship's bow or stern finds the boat
	if s != null:
		var sd: Dictionary = defs.get_def("structures", s.type)
		var bits := PackedStringArray()
		if sd.has("burns"):
			bits.append("lit, %s of fuel" % _duration(int(Fire.hours_left(defs, s) * 60)) if float(s.get("fuel", 0.0)) > 0.0 else "the fire is out")
		var shown: bool = s.has("storage") and Theft.owner(world, defs, s, pc) == "" and not Livestock.is_nest(defs, s)   # 0.39: your own store's things, as icons below
		if Livestock.is_nest(defs, s):   # 0.38 playtest
			bits.append(Livestock.nest_words(world, defs, s).trim_suffix("."))
		elif s.has("storage"):
			if not shown:
				bits.append("holds %d kind%s of thing" % [s.storage.size(), "" if s.storage.size() == 1 else "s"])
			var fd := _food_days(s)
			if fd >= 0.0:  # 0.24
				bits.append(("no food in the stores for %s" % _household_words(s)) if fd <= 0.0 else "food for about %s for %s" % [_days_words(fd), _household_words(s)])   # 0.94: none, said so
		if sd.has("grows"):   # 0.54: a young tree or bush (systems/saplings.gd)
			bits.append(Saplings.words(world, defs, s).trim_suffix("."))
		if Snares.is_trap(s):   # 0.96: what a snare holds, and whose (1.1: a fish trap too)
			bits.append(Snares.words(world, defs, s, EventText._place(world, String(s.get("owner", ""))) if String(s.get("owner", "")) != "" else ""))
		if s.has("crop") and not s.crop.is_empty():
			var crop: Dictionary = s.crop
			var cd: Dictionary = defs.get_def("crops", String(crop.id))
			bits.append(("%s, dead (%s)" % [cd.label.to_lower(), crop.failed]) if String(crop.get("failed", "")) != "" else
					("%s, %s" % [cd.label.to_lower(), "ripe" if float(crop.progress) >= float(cd.grow_days) else "%d of %d days" % [int(crop.progress), int(cd.grow_days)]]))
		var pic: Texture2D = Pictures.of(defs, "crop:" + String(s.crop.id)) if s.has("crop") and not s.crop.is_empty() else Pictures.of(defs, "structure:" + String(s.type))
		sheet.note("%s%s." % [sd.label, (": " + ", ".join(bits)) if not bits.is_empty() else ""], Palette.HEARTH, pic)
		if bits.is_empty() and Buildings.purpose(defs, String(s.type)) != "":   # 0.60 (playtest: a long press on the quarry works said only "Quarry works."): what it is for, as its sheet says
			sheet.note(Buildings.purpose(defs, String(s.type)), Palette.MUTED)
		_door_note(world.dwelling_at(tile))   # 0.49: open to you, or shut, and why
		if shown and not s.storage.is_empty():
			var held := []
			for st in _sorted_stacks(s.storage):
				held.append(_item_thing(String(st.item), Inventory.grade(st), int(st.qty)))
			sheet.icons(held, "Holds")
		if sd.has("build") and not bool(sd.get("loose", false)):  # 0.23: anything built can come down
			var sid: int = s.id
			var why_not := Dismantle.refusal(world, defs, world.pc_entity(), s)
			sheet.action("Take down the %s…" % String(sd.label).to_lower(), why_not if why_not != "" else "Asks first. Half its materials come back.", why_not == "", func(): _open_dismantle(sid))
	var plan = Building.plan_at(world, defs, tile)
	if plan != null:
		var miss := Building.missing(defs, plan)
		sheet.note("A plan for a %s: %s." % [defs.get_def("structures", plan.type).label.to_lower(), ("needs " + Building.materials_words(defs, miss)) if not miss.is_empty() else "materials in, work to do"], Palette.HEARTH)
	# The ground.
	var ground := PackedStringArray()
	if not bool(t.get("walkable", true)):
		ground.append("can't be walked on")
	elif float(t.get("move_cost", 1.0)) > 1.0:
		ground.append("slow going")
	for prop in t.get("properties", {}):
		ground.append("%s here for the taking" % ("fresh water" if prop == "hydration" else prop))
	sheet.note("%s%s." % [t.label, (": " + Words.and_list(ground)) if not ground.is_empty() else ""], Palette.TEXT)
	# 0.39: what the ground gives, as the icons of what each gathering yields, in three groups
	# (a faded icon alone wouldn't say whether it's the season or the picking).
	var gives := {"now": [], "season": [], "picked": []}
	var worked := PackedStringArray()
	for pid in defs.listed("processes"):
		var d: Dictionary = defs.get_def("processes", pid)
		var req: Dictionary = d.get("requires", {})
		if d.kind != "gather" or not req.has("terrain_tag") or not req.terrain_tag in t.get("tags", []):
			continue
		var in_season: bool = not req.has("season") or Clock.season(world.time, defs.config.calendar) in req.season
		var felled: bool = Work.bare(world, Work.standing_of(defs, pid), tile)   # 0.96: the trees felled, the game gone with them till they grow back
		var picked: bool = Work.depleted(world, tile, pid) or felled
		var outs: Array = d.get("outputs", [])
		var out_item := String(outs[0].item) if not outs.is_empty() else ""
		var state: String = ("not in season (%s)" % Work.list_words(req.season)) if not in_season else (("gone with the trees, back when they grow again" if felled else "picked clean for now") if picked else "there for the taking")
		var lw := Land.words(world, defs, pid, tile)   # 0.50: how hard the land about here has been worked
		if lw != "" and in_season:
			state += "; the ground about is %s" % lw
			if Land.mult_at(world, defs, pid, tile) < 0.9 * Years.land_mult(world, defs):
				worked.append("%s %d%%" % [String(d.label).to_lower(), roundi(Land.mult_at(world, defs, pid, tile) * 100.0)])
		var group: Array = gives["now" if in_season and not picked else ("season" if not in_season else "picked")]
		var same := group.filter(func(g): return out_item != "" and String(g.get("item", "")) == out_item)
		if not same.is_empty():   # two ways to the same thing (cut poles, fell timber): one icon, both named
			same[0].title += " · " + String(d.label)
			same[0].ways.append("%s: %s." % [d.label, state])
			same[0].body = "\n".join(same[0].ways) + "\n\n" + _item_words(out_item)
			continue
		var thing: Dictionary = _item_thing(out_item) if out_item != "" else {"tex": null, "abbr": String(d.label).left(5)}
		thing.item = out_item
		thing.ways = ["%s: %s." % [d.label, state]]
		thing.title = String(d.label)
		thing.body = "%s%s" % [thing.ways[0], ("\n\n" + _item_words(out_item)) if out_item != "" else ""]
		thing.dim = not in_season or picked
		group.append(thing)
	if not (gives.now.is_empty() and gives.season.is_empty() and gives.picked.is_empty()):
		sheet.heading("The ground gives")
		sheet.icon_groups([{"word": "Now", "things": gives.now, "colour": Palette.GOOD}, {"word": "Not in season", "things": gives.season},
				{"word": "Picked clean", "things": gives.picked}])
	_land_note(Strain.place_at(world, defs, tile))   # 0.50: the land here, worn by casting
	if not worked.is_empty():   # 0.50: the land worked hard about here gives less a round (sim/systems/land.gd)
		sheet.note("Worked hard about here, a round gives less than on fresh ground: %s. Further off it may be better." % ", ".join(worked), Palette.HEARTH)
	var game := Wildlife.words(world, defs, tile)   # 0.57: the rabbits and deer about (systems/wildlife.gd)
	if game != "":
		sheet.note(game, Palette.MUTED)
	sheet.fit()


# --- offers (0.12) -------------------------------------------------------------------------

## Someone has come over with an offer: the sheet to answer it. Opens over nothing else;
## if a sheet is up, the status line keeps the offer until it lapses.
func _open_offer(from_talk := false) -> void:
	var pc := world.pc_entity()
	if not pc.ai.has("offer") or (sheet.visible and not from_talk) or _sleeping:
		return
	_stop_time()
	var o: Dictionary = pc.ai.offer
	var from = world.entities.get(int(o.get("from", -1)))
	sheet.open("%s has an offer" % (from.name if from != null else "Someone"))
	sheet.centre_card()   # 0.93: centred, above the pad, its buttons deaf for a moment
	sheet.note(Offers.words(world, defs, o), Palette.TEXT)
	match String(o.get("what", "")):
		"teach":
			sheet.note("Accept, and the lesson counts while you practise the skill beside them, or just stand with them, with time running.")
		"learn":   # 0.99 (asked_to_teach): yes is the lesson you'd have offered, begun now
			sheet.note("Accept, and you teach them now: stay beside them with time running.")
		"help":
			sheet.note("Accept, and they work on the plan for a few hours.")
		"join":   # 0.67: one more for your band (sim/systems/trip.gd)
			sheet.note("Accept, and they're of your band: they come to you, and go when you set out.")
		"help_me":
			sheet.note("Accept, and you've promised: go to the flag and %s within a day. Let it slide and they'll think less of you." % ("do the work there" if o.has("field") else "work on it, or bring what it lacks"))
	var passed: String = Offers.stale(world, defs, o)
	if passed != "":   # 0.72: nothing left to help with: one answer, and it costs nothing
		sheet.note("%s Nothing owed either way." % passed, Palette.GOOD)
		sheet.action("All right", "", true, func():
			_command({"type": "answer", "accept": false})
			sheet.close())
		sheet.fit()
		return
	sheet.note("Declining costs a little of their regard; accepting earns some.", Palette.MUTED)
	# 0.62 (playtest: "If I decline someone teaching me something three times in a row they should
	# stop offering incessantly"): the last refusal in a row is said before it's made.
	if from != null and Offers.declined_row(world, pc.id, from.id, Offers.key_of(o)) >= Offers.DECLINED_ROW - 1:
		sheet.note("Decline it again and %s will stop offering it for a while." % from.name, Palette.HEARTH)
	var what := String(o.get("what", ""))
	sheet.action("Accept", "", true, func():
		var ok: bool = _command({"type": "answer", "accept": true})
		sheet.close()
		if ok and what == "join" and from != null:
			hud.toast("%s joins your band." % from.name, Palette.GOOD, 4.0)   # 0.67
		# 0.60 (playtest: "for tamsin's lesson, you need to tap the dpad once before the lesson
		# starts"): a lesson or a hand that was agreed starts at once, as one asked for does (0.27).
		if ok and what in ["teach", "help", "learn"]:
			_begin())
	sheet.action("Decline", "", true, func():
		_command({"type": "answer", "accept": false})
		sheet.close()
		var last: Dictionary = world.events[-1] if not world.events.is_empty() else {}
		if String(last.get("kind", "")) == "offer_declined" and int(last.get("data", {}).get("rest", 0)) == 1 and from != null:
			hud.toast("%s won't offer that again for a while." % from.name, Palette.TEXT, 5.0))
	sheet.fit()


# --- 0.72: a starving pet calls on you (sim/systems/pets.gd) ---------------------------------

## Its call is shown once, as a talk sheet, when nothing else is up: no sheet open, not asleep, not
## in a fight (the sim raised it only out of danger; this waits out one begun since).
## 0.98 (the designer: "why no invite to the Sally?"): a housemate leading the household out asks
## you along: a card, once, when nothing else is up (sim/systems/sally.gd `invite`).
var _sally_invite_shown := -1

func _sally_invite_watch() -> void:
	var inv: Dictionary = Sally.invite_of(world)
	if inv.is_empty() or int(inv.t) == _sally_invite_shown or sheet.visible or _sleeping or hud.in_fight_mode():
		return
	_open_sally_invite.call_deferred()


func _open_sally_invite() -> void:
	var inv: Dictionary = Sally.invite_of(world)
	if inv.is_empty() or sheet.visible:
		return
	_sally_invite_shown = int(inv.t)
	var leader = world.entities.get(int(inv.l))
	_stop_time()
	sheet.open("Going out")
	sheet.centre_card()
	var s: Dictionary = leader.ai.get("sally", {})
	var band := String(s.get("nm", ""))
	var n := int(s.get("f", []).size())
	sheet.note("%s is leading the household out against %s%s. Come with them?" % [leader.name, EventText._band_words({"data": {"nm": band}}),
			(", %d with them" % n) if n > 0 else ", alone"], Palette.TEXT, Pictures.figure(world, defs, leader))
	sheet.action("Go with them", "You keep at %s's side and fight beside them; walk off with the pad any time." % leader.name, true, func():
		_command({"type": "sally_join", "choice": "go"})
		sheet.close())
	sheet.action("Stay here", "They go without you.", true, func():
		_command({"type": "sally_join", "choice": "stay"})
		sheet.close())
	sheet.fit()


func _pet_call_watch() -> void:
	var c: Dictionary = Pets.pending(world, defs, false)
	if c.is_empty() or _call_key(c) == _pet_call_shown or sheet.visible or _sleeping or hud.in_fight_mode():
		return
	_open_pet_call.call_deferred()


# --- 0.94: a poisoning you saw (sim/systems/parity.gd) ----------------------------------------

## The card comes up once, when nothing else is: tell the head, confront the poisoner, or say nothing.
func _spotted_watch() -> void:
	var sp: Dictionary = Parity.spotted(world)
	if sp.is_empty() or int(sp.get("t", -1)) == _spotted_shown or sheet.visible or _sleeping or hud.in_fight_mode():
		return
	_open_spotted.call_deferred()


func _open_spotted() -> void:
	var sp: Dictionary = Parity.spotted(world)
	if sp.is_empty() or sheet.visible or _sleeping or hud.in_fight_mode():
		return
	_spotted_shown = int(sp.t)
	_stop_time()
	var by = world.entities.get(int(sp.by))
	var bn: String = by.name if by != null else "someone"
	var s = Parity._structure(world, int(sp.s))
	var what := String(defs.get_def("structures", String(s.type)).get("label", "store")).to_lower() if s != null else "store"
	var place := Places.label(world, String(sp.p))
	var head = Places.head_of(world, defs, String(sp.p))
	sheet.open("You saw it")
	sheet.centre_card()
	sheet.note("%s poured something into %s's %s." % [bn, place, what], Palette.TEXT, Pictures.figure(world, defs, by) if by != null else null)
	var tw: String = Parity.answer_refusal(world, defs, "tell")
	sheet.sure_action("Tell %s" % (head.name if head != null else "the head"), tw if tw != "" else "They'll throw it out before anyone falls ill, and think the worse of %s." % bn, tw == "", func():
		if _command({"type": "spotted", "choice": "tell"}):
			sheet.close())
	var cw: String = Parity.answer_refusal(world, defs, "confront")
	sheet.sure_action("Confront %s" % bn, cw if cw != "" else "To their face. The bold may come at you; the rest may think better of it.", cw == "", func():
		if _command({"type": "spotted", "choice": "confront"}):
			sheet.close())
	sheet.action("Say nothing", "Let it be.", true, func():
		_command({"type": "spotted", "choice": "nothing"})
		sheet.close())
	sheet.fit()


func _call_key(c: Dictionary) -> String:
	return "%d:%d" % [int(c.get("animal", -1)), int(c.get("t", 0))]


## The talk sheet (playtest: "if it's starving get it to meow at you in a talk dialogue with some
## 'maybe it's hungry' text"): its words from its data, Feed it (from the pack, else the stores at
## home) and Not now.
func _open_pet_call() -> void:
	var c: Dictionary = Pets.pending(world, defs, false)
	if c.is_empty() or sheet.visible or _sleeping or hud.in_fight_mode():
		return
	var pc := world.pc_entity()
	var pet = world.entities.get(int(c.animal))
	_pet_call_shown = _call_key(c)
	_stop_time()
	sheet.open(Pets.called(defs, pet))
	sheet.centre_card()   # 0.93: it comes up by itself too
	sheet.note(Pets.call_words(defs, pet), Palette.TEXT, Pictures.figure(world, defs, pet))
	sheet.note(Pets.hint_words(defs, pet), Palette.HEARTH)
	var why: String = Pets.refusal(world, defs, pc, pet)
	var src: Dictionary = Pets.source(world, defs, pc, pet)
	var kept: bool = Livestock.is_kept(pet)
	var said: String = Pets.called(defs, pet)
	sheet.action("Feed them", ("Give them %s." % Pets.source_words(defs, src)) if why == "" else why, why == "", func():
		if _command({"type": "pet_call", "choice": "feed"}):
			if not kept:   # (a kept one's meal is toasted by its own event)
				hud.toast("%s eats." % said, Palette.GOOD, 2.5)
			sheet.close())
	sheet.action("Not now", "They will keep on at you while they're hungry.", true, func():
		_command({"type": "pet_call", "choice": "not_now"})
		sheet.close())
	sheet.fit()


## Feed it, on the sheet of a hungry pet of yours.
func _pet_feed_row(who) -> void:
	var pc := world.pc_entity()
	if not Pets.is_pet(world, defs, who) or not Pets.keeps(world, pc, who) or not Pets.hungry(defs, who):
		return
	var why: String = Pets.refusal(world, defs, pc, who)
	var id: int = who.id
	sheet.action("Feed them", ("Give them %s." % Pets.source_words(defs, Pets.source(world, defs, pc, who))) if why == "" else why, why == "", func():
		if _command({"type": "feed_pet", "animal": id}):
			sheet.close())


# --- petitions (0.39: the storyteller, sim/systems/story.gd, petitions.gd) ---------------------

## Someone has come with a petition: the sheet to answer it. It waits a day or more, so it
## opens over nothing else; its row at the top of Talk (`_petition_row`, `from_talk`) opens it
## again. Letting it lapse is an answer too (refusal), and the sheet says so.
func _open_petition(from_talk := false) -> void:
	var pc := world.pc_entity()
	if not pc.ai.has("petition") or (sheet.visible and not from_talk) or _sleeping:
		return
	_stop_time()
	var p: Dictionary = pc.ai.petition
	if Defend.owns(String(p.get("kind", ""))):
		_open_defend_card()   # 0.69: a call to arms has its own card
		return
	var from = world.entities.get(int(p.get("from", -1)))
	if String(p.get("kind", "")) == "settle":   # 0.96: someone asks to come and live there (sim/systems/welcome.gd)
		sheet.open("Asking to live here · %s" % String(p.get("nm", from.name if from != null else "someone")))
	elif String(p.get("kind", "")) == "trip_end":   # 1.2: the band's errand is done (sim/systems/trip_end.gd)
		sheet.open("Your band · %s" % String(p.get("nm", from.name if from != null else "someone")))
	elif Expel.owns(String(p.get("kind", ""))):   # 0.96: as head, whether a breaker goes (sim/systems/expel.gd)
		sheet.open("%s's covenant" % _cap(String(p.get("far_name", "The village"))) if p.has("cov") else "Magic in %s" % String(p.get("far_name", "the village")))
	else:
		sheet.open(("Asking for help · %s" if Asks.owns(String(p.get("kind", ""))) else "A petition · %s") % String(p.get("nm", from.name if from != null else "someone")))   # 0.50
	sheet.centre_card()   # 0.93
	sheet.note(Petitions.words(world, defs, p), Palette.TEXT)
	var passed: String = Petitions.stale(world, defs, p)
	if passed != "":   # 0.72: the need has passed: nothing owed either way, and no refusal to make
		sheet.note("%s Nothing owed either way." % passed, Palette.GOOD)
	else:
		var lapse: String = Petitions.lapse_words(p)   # 0.78: a border's choices have their own default (sim/systems/culture.gd)
		sheet.note(("It waits %s, at the top of Talk. " % Petitions.left_words(world, p)) + (lapse if lapse != "" else "Leave it unanswered and that is an answer too: a refusal."), Palette.MUTED)
	for o in Petitions.options(world, defs, p):
		var choice := String(o.id)
		sheet.sure_action(String(o.label), String(o.sub), bool(o.can), func():   # 0.69.1: a second tap decides it (Rows.sure_press)
			if _command({"type": "petition", "choice": choice}):   # (a refusal of the command is toasted by _command)
				sheet.close()
				if not Sally.refused_band(world, world.pc_entity()).is_empty():
					_open_band_card.call_deferred())   # 0.66: refused: Lead them out
	sheet.fit()


# --- 0.69: a call to arms (sim/systems/defend.gd) ----------------------------------------------

var _defend_picks := []   # who the player picked to send (view only, until sent)
var _defend_call := -1


## The call's card: who is attacked, by whom, how far, how many could go, the time left; Send
## fighters (the picker), I'll come, and refusing (behind a second tap).
func _open_defend_card() -> void:
	var pc := world.pc_entity()
	var p: Dictionary = pc.ai.get("petition", {})
	var c: Dictionary = Defend.by_id(world, int(p.get("call", -1)))
	if c.is_empty():
		return
	if _defend_call != int(c.id):
		_defend_call = int(c.id)
		_defend_picks = Defend.default_picks(world, defs, c)
	var at := String(c.p)
	sheet.open("A call to arms · %s" % _cap(Places.label(world, at)))
	sheet.centre_card()   # 0.93
	var can: Array = Defend.sendable(world, defs, String(c.d))
	var walk: int = Defend.hours_away(world, defs, String(c.d), at, can.slice(0, maxi(1, ceili(can.size() * 0.5))) if not can.is_empty() else [])
	var me: int = Defend.hours_away(world, defs, String(c.d), at, [pc])
	var left: int = Defend.hours_left(world, c)
	var chips := [{"id": "people", "text": str(int(c.n)), "tone": "bad"}, {"id": "time", "text": "%dh" % walk, "tone": ""}]
	if left >= 0:
		chips.append({"id": "damage", "text": "%dh" % left, "tone": "bad" if left < walk else ""})
	var duty: String = {"levy": "You owe them a levy", "protector": "Under your protection", "ally": "Your ally"}.get(String(c.k), "")
	sheet.compact({"icon": Pictures.stat("melee"), "words": "%s · %s" % [_cap(Places.label(world, at)), String(c.nm)], "chips": chips,
			"sub": "%s. %d of them; %dh's walk%s." % [duty, int(c.n), walk, (", they strike in %dh" % left) if left >= 0 else ""],
			"title": "Attacked", "more": Petitions.words(world, defs, p), "act": func(): pass})
	var sub_send := ("%d could go." % can.size()) if not can.is_empty() else "Nobody here could go."
	sheet.compact({"icon": Pictures.stat("belonging"), "words": "Send fighters", "enabled": not can.is_empty(),
			"chips": [{"id": "people", "text": "%d/%d" % [_defend_picks.size(), can.size()], "tone": ""}, {"id": "time", "text": "%dh" % walk, "tone": ""}],
			"sub": sub_send, "title": "Send fighters", "act": func(): _open_defend_pick()})
	sheet.sure_compact({"icon": Pictures.figure(world, defs, pc), "words": "I'll come", "enabled": pc.combat.is_empty(),   # 0.69.1: a second tap gives your word
			"chips": [{"id": "time", "text": "%dh" % me, "tone": "bad" if left >= 0 and left < me else ""}],
			"sub": "Get there before they strike: then it's a fight there.", "title": "I'll come",
			"act": func():
				if _command({"type": "defend", "call": int(c.id), "choice": "come", "ids": []}):
					hud.toast("You said you'd come: get to %s within %s." % [Places.mid(world, at), ("%dh" % left) if left >= 0 else "the day"], Palette.TEXT, 7.0)
					sheet.close()})
	var no_label := "Refuse the levy" if String(c.k) == "levy" else "Stay out of it"
	sheet.compact({"icon": Pictures.stat("safety"), "words": no_label, "chips": [{"text": "word", "tone": "bad"}],
			"sub": "Your word is broken.", "title": no_label, "act": func(): _open_defend_refuse()})
	sheet.note("Waits %s." % Petitions.left_words(world, p), Palette.MUTED)
	sheet.fit()


## Who goes: the village's grown fighters, the best first; a tap picks or drops one.
func _open_defend_pick() -> void:
	var pc := world.pc_entity()
	var c: Dictionary = Defend.by_id(world, _defend_call)
	if c.is_empty():
		sheet.close()
		return
	var can: Array = Defend.sendable(world, defs, String(c.d))
	_defend_picks = _defend_picks.filter(func(id): return can.any(func(e): return e.id == int(id)))
	sheet.open("Send fighters · %s" % _cap(Places.label(world, String(c.p))))
	for e in can:
		var eid: int = e.id
		var picked: bool = eid in _defend_picks
		sheet.compact({"icon": Pictures.figure(world, defs, e), "words": ("✓ " if picked else "") + e.name,
				"chips": [{"id": "melee", "text": "%.1f" % Threat.fighter(world, defs, e), "tone": "good" if picked else ""},
					{"id": "hp", "text": "%d" % int(e.hp), "tone": ""}],
				"sub": "Going." if picked else "Staying.", "title": e.name,
				"act": func():
					if eid in _defend_picks:
						_defend_picks.erase(eid)
					else:
						_defend_picks.append(eid)
					_open_defend_pick()})
	var going: Array = can.filter(func(e): return e.id in _defend_picks)
	var walk: int = Defend.hours_away(world, defs, String(c.d), String(c.p), going) if not going.is_empty() else 0
	var left: int = Defend.hours_left(world, c)
	var send_chips := [{"id": "people", "text": str(going.size()), "tone": ""}]
	if not going.is_empty():
		send_chips.append({"id": "time", "text": "%dh" % walk, "tone": "bad" if left >= 0 and left < walk else ""})
	sheet.sure_compact({"icon": Pictures.stat("melee"), "words": "Send %d" % going.size(), "chips": send_chips, "enabled": not going.is_empty(),   # 0.69.1: a second tap sends them
			"sub": "Pick who goes." if going.is_empty() else "They set out now.", "title": "Send them",
			"act": func():
				if _command({"type": "defend", "call": int(c.id), "choice": "send", "ids": _defend_picks.duplicate()}):
					sheet.close()})   # (their setting out is toasted from its event)
	sheet.nav("Back", "", true, func(): _open_defend_card())
	sheet.fit()


## The second tap before refusing: what it costs.
func _open_defend_refuse() -> void:
	var c: Dictionary = Defend.by_id(world, _defend_call)
	if c.is_empty():
		sheet.close()
		return
	var at := Places.mid(world, String(c.p))   # (mid-sentence: "Your word to the hermitage")
	var label := "Refuse the levy?" if String(c.k) == "levy" else "Stay out of it?"
	sheet.open(label)
	sheet.note("Your word to %s is broken: its people will think less of you, and word gets round. Break it twice and the pact is over." % at, Palette.DANGER)
	sheet.nav("Leave it", "Back to the call.", true, func(): _open_defend_card())
	sheet.sure_action("Refuse" if String(c.k) == "levy" else "Stay out of it", "", true, func():   # 0.69.1: and a second tap
		if _command({"type": "defend", "call": int(c.id), "choice": "refuse", "ids": []}):
			sheet.close())   # (the broken word is toasted from its event)
	sheet.fit()


# --- 0.66: lead them out (sim/systems/sally.gd) ------------------------------------------------

## The band whose demand was refused: where they are, and Lead them out (or Go home once out).
## Opened after refusing, from a band member's Talk sheet (its rows), and Do → Here (its rows).
func _open_band_card() -> void:
	var pc := world.pc_entity()
	var on := Sally.refused_band(world, pc)
	if on.is_empty() and pc.ai.get("sally", {}).is_empty():
		return
	if sheet.visible or _sleeping:
		return
	_stop_time()
	var g = world.entities.get(int(on.get("g", -1))) if not on.is_empty() else null
	sheet.open("Refused · %s" % (String(g.name) if g != null else "the band"))
	if not on.is_empty():
		var at := Sally.band_spot(world, on, pc.pos)
		var d: int = Combat.dist(pc.pos, at) if at.x >= 0 else -1
		sheet.note("%d of them, coming for the stores. The village will post a watch.%s" % [Lazy.l("res://sim/systems/story.gd")._alive_members(world, on).size(),
				(" Their camp is %d tiles %s." % [d, Places.bearing(Rect2i(pc.pos, Vector2i.ONE), at)]) if d > 1 else ""], Palette.DANGER)
	_sally_rows(on, func(): sheet.close())
	sheet.fit()


## The rows: Lead them out (before setting out), Go home (out). `after` once a row is tapped.
func _sally_rows(on: Dictionary, after: Callable) -> void:
	var pc := world.pc_entity()
	var out: Dictionary = pc.ai.get("sally", {})
	if not out.is_empty():
		var with := []
		for id in out.get("f", []):
			var f = world.entities.get(int(id))
			if f != null and f.alive and f.ai.has("follow"):
				with.append(f.name)
		if not with.is_empty():   # 0.79: the band's orders, here too
			_order_rows(after)
		sheet.compact({"icon": Pictures.stat("safety"), "words": "Go home", "chips": [{"id": "belonging", "text": str(with.size()), "tone": ""}],
				"sub": ("Call it off: %s go home." % _and_list(with)) if not with.is_empty() else "Call it off.",
				"act": func():
					if _command({"type": "recall"}):
						hud.toast("Called off: they go home." if not with.is_empty() else "Called off.", Palette.TEXT, 4.0)
					after.call()})
		return
	if on.is_empty():
		return
	var fs: Array = Sally.followers_for(world, defs, pc)
	var odds: float = Sally.odds(Sally.strength(world, defs, [pc] + fs), Sally.band_strength(world, defs, on))
	var stays := PackedStringArray()
	for r in Sally.who_stays(world, defs, pc):
		stays.append("%s (%s)" % [r[0].name, r[1]])
	var why := Sally.lead_refusal(world, defs, pc, on)
	var sub := ("%s come with you, keep near you, and fight when you do." % _and_list(fs.map(func(f): return f.name))) if not fs.is_empty() else "Nobody of the household can come: you'd go alone."
	if not stays.is_empty():
		sub += " Staying: %s." % Words.and_list(stays)
	sheet.sure_compact({"icon": Pictures.stat("melee"), "words": "Lead them out", "enabled": why == "",   # 0.69.1: a second tap sets out
			"chips": [{"id": "belonging", "text": str(fs.size()), "tone": ""},
				{"text": "%d%%" % roundi(odds * 100.0), "tone": "good" if odds >= 0.6 else ("bad" if odds < 0.4 else "")}],
			"sub": why if why != "" else sub, "title": "Lead them out · odds %d%%" % roundi(odds * 100.0),
			"act": func():
				if _command({"type": "lead_out", "on": int(on.id)}):
					hud.toast(("%s with you. Go to their camp and attack: they fight when you do. Do → Here → Go home ends it." % _and_list(fs.map(func(f): return f.name))) if not fs.is_empty()
							else "You go alone. Do → Here → Go home ends it.", Palette.TEXT, 7.0)
				after.call()})


# --- 0.67: bands for your own endeavours (sim/systems/trip.gd) ----------------------------------------

var _trip_stand_in := -1   # the stand-in chosen on the band's sheet (view only: the suggestion until chosen)

## 0.97 (playtest: "Seek a teacher - Sedgeham, with 0. Do > Here: Go home ... all of that seems
## wrong"): the trip under way as a phrase, for the status line ("Seeking a teacher at Sedgeham").
const TRIP_PHRASES := {"raid": "Raiding %s", "trade": "Taking goods to %s", "hunt": "Hunting by %s", "forage": "Foraging by %s",
		"fish": "Fishing by %s", "patrol": "On patrol to %s", "explore": "Exploring toward %s", "tend": "Tending the sick at %s",
		"seek": "Seeking a teacher at %s", "prospect": "Prospecting toward %s", "quarry": "Digging at %s"}


static func _trip_words(kind: String, where: String) -> String:
	if where == "":
		return "%s trip" % String(TRIP_NAMES.get(kind, "Out on a"))
	return String(TRIP_PHRASES.get(kind, "Out toward %s")) % _cap(where)


## "on your own", "with 1 other", "with 4 others".
static func _company_words(n: int) -> String:
	if n <= 0:
		return "on your own"
	return "with %d other%s" % [n, "" if n == 1 else "s"]


const TRIP_NAMES := {"raid": "Raid", "trade": "Caravan", "hunt": "Hunt", "forage": "Forage", "fish": "Fish", "patrol": "Patrol", "explore": "Explore", "tend": "Tend", "seek": "Seek a teacher", "prospect": "Prospect", "quarry": "Work party"}
const TRIP_WHAT := {"raid": "On a village's stores, with fighters.", "trade": "Goods to a village, or out a gate. Carts carry more.",
		"hunt": "Deer, rabbits, and snares, with hunters.", "forage": "Berries, mushrooms, and roots, with foragers.",
		"fish": "Fishing, with anglers.", "patrol": "At a band's camp, a place heard of, or round home.",
		"explore": "A ruin or old site searched, or a land out a gate scouted.",
		"tend": "To a village with sick, its sick treated by your healers.",
		"seek": "A skill nobody at home knows, learned from a teacher elsewhere. The band works for their keep.",
		"prospect": "To where a tale says there's ore, to see if it's true.",
		"quarry": "Days digging far stone, ore, or silver, and home laden. Carts carry more."}   # 0.96 (sim/systems/seek.gd)   # 0.92 (sim/systems/explore_trip.gd)


func _trip_icon(k: String) -> Texture2D:
	match k:
		"raid":
			return Pictures.stat("melee")
		"trade":
			return UI.icon(defs, "handcart") if defs.has("items", "handcart") else Pictures.stat("tool")
		"hunt":
			return Pictures.stat("ranged")
		"forage":   # 0.91
			return Pictures.skill(defs, "foraging")
		"fish":
			return UI.icon(defs, "raw_fish") if defs.has("items", "raw_fish") else Pictures.stat("water")
		"explore":   # 0.92
			return Pictures.stat("realm")
		"tend":   # 0.92
			return Pictures.skill(defs, "medicine")
		"seek":   # 0.96
			return Pictures.stat("skills")
		"prospect":   # 0.96 (sim/systems/prospect.gd)
			return UI.icon(defs, "iron_ore") if defs.has("items", "iron_ore") else Pictures.stat("realm")
		"quarry":   # 1.2 (sim/systems/parties.gd)
			return UI.icon(defs, "stone") if defs.has("items", "stone") else Pictures.stat("tool")
	return Pictures.stat("safety")


## 0.84: "1 place", "14 places" (a count says what it counts).
func _count_words(n: int, one: String, many := "") -> String:
	return "%d %s" % [n, one if n == 1 else (many if many != "" else one + "s")]


## Hours' walk for `d` tiles: "3h".
func _walk_chip(d: int) -> Dictionary:
	var per: float = 3600.0 / maxf(1.0, float(defs.config.clock.get("tile_walk_seconds", 60)))
	return {"id": "time", "text": "%dh" % maxi(1, roundi(float(d) * 1.2 / per)), "tone": ""}


## Talk → Band: what you'll do (the trip setter), or your band's sheet.
func _open_band() -> void:
	if _sleeping or not world.pc_entity().alive:
		return
	_stop_time()
	var pc := world.pc_entity()
	sheet.open("Your band")
	_people_tabs("band")
	if not Atlas.band_from_away(world).is_empty():   # 0.79: a band led onto another map goes home without you
		var away := Atlas.band_from_away(world)
		sheet.compact({"icon": Pictures.stat("people"), "words": "Leave band", "chips": [{"id": "people", "text": str(away.size()), "tone": ""}],
				"sub": "They will go back home without you.", "title": "Leave band",
				"act": func(): _ask_leave_band()})
	var cg = CampBand.band_of(world, defs, pc)   # 0.92: a band for good
	if cg != null and not cg.ai.has("trip"):
		if Groups.leader_id(cg) == pc.id:
			_camp_rows().camp_sheet(cg)
		else:
			var cl = Groups.leader(world, cg)
			sheet.note("Of %s, led by %s." % [cg.name, cl.name if cl != null else "nobody"], Palette.TEXT, Pictures.stat("people"))
		sheet.fit()
		return
	var g = Trip.band_of(world, pc)
	if g == null:
		# 0.82 (the designer: "No how-to text on screens"; "halve the width of buttons that don't need
		# it"): the four kinds two to a row, how many places each could go as a pennant and a number;
		# how a band is gathered is Help's (Your own band)
		sheet.begin_pairs()
		for k in Trip.KINDS:
			var kk: String = k
			var n: int = Trip.targets(world, defs, pc, k).size()
			var unit := "skill" if k == "seek" else "place"   # (0.96: a search for a teacher counts the skills to seek)
			sheet.compact({"icon": _trip_icon(k), "words": String(TRIP_NAMES[k]), "chips": [{"id": "realm", "text": _count_words(n, unit), "tone": "", "title": "Skills" if k == "seek" else "Places", "body": "%d %s you could go for it." % [n, unit if n == 1 else unit + "s"]}],   # 0.68 (playtest: "what's the little number next to the dartboard icon?": it is how many places you could go) 0.84 (playtest: "Patrol is 1, something else was 14": the bare number again, so it says "14 places")
					"enabled": n > 0, "why": "" if n > 0 else "Nowhere to go", "note": "" if n > 0 else "Nowhere to go", "note_colour": Palette.WHY,
					"sub": String(TRIP_WHAT[k]) if n > 0 else "Nowhere to go for it.", "title": String(TRIP_NAMES[k]),
					"act": func(): _open_trip_targets(kk)})
		sheet.end_pairs()
		sheet.fit()
		return
	_band_sheet(g)
	sheet.fit()


## Where a trip of kind `k` could go: one row each. 0.91: `moving` the band already set (the band's
## top row, tapped while it gathers): a row moves it there (`trip_where`), the band kept.
func _open_trip_targets(k: String, moving := false) -> void:
	var pc := world.pc_entity()
	sheet.open("%s · where to" % String(TRIP_NAMES.get(k, "Trip")))
	if moving:
		var tr0: Dictionary = Trip.state(Trip.band_of(world, pc))
		for t in Trip.targets(world, defs, pc, k):
			var to0 := String(t.to)
			var here: bool = to0 == String(tr0.get("to", ""))
			var why0 := Trip.where_refusal(world, defs, pc, to0)
			sheet.compact({"icon": _trip_icon(k), "words": _cap(String(t.nm)), "chips": [_walk_chip(int(t.d))] + ([{"text": "now", "tone": "good"}] if here else []),
					"enabled": here or why0 == "", "sub": "" if here else why0,
					"act": func():
						if here or _command({"type": "trip_where", "to": to0}):
							_open_band()})
		sheet.nav("Back", "", true, func(): _open_band())
		sheet.fit()
		return
	_people_tabs("band")
	if k == "seek":
		_seek_targets(pc)
		return
	for t in Trip.targets(world, defs, pc, k):
		var to := String(t.to)
		var chips := [_walk_chip(int(t.d))]
		if t.has("n"):   # (0.84: who lives there or is in that band, said as people, not a bare number)
			chips.append({"id": "people", "text": _count_words(int(t.n), "person", "people"), "tone": ""})
		if t.has("days"):
			chips.append({"id": "time", "text": "%dd" % (2 * int(t.days) + Trip.STAY_DAYS), "tone": ""})
		var why := Trip.set_refusal(world, defs, pc, k, to)
		sheet.compact({"icon": _trip_icon(k), "words": _cap(String(t.nm)), "chips": chips, "enabled": why == "",
				"sub": why if why != "" else ("Beyond the gate: there and back %d days. You see them off at the gate." % (2 * int(t.days) + Trip.STAY_DAYS) if t.has("days") else ""),
				"act": func():
					if _command({"type": "trip_set", "k": k, "to": to}):
						_trip_stand_in = -1
						_open_band()})
	sheet.nav("Back", "", true, func(): _open_band())
	sheet.fit()


## 0.96: Seek a teacher · which skill: a row a taught skill nobody at home knows (its icon and name), the
## walk to where the band goes first, and what is known of where (heard of a teacher there, or asking).
func _seek_targets(pc) -> void:
	for t in Trip.targets(world, defs, pc, "seek"):
		var sk := String(t.to)
		var label := String(defs.get_def("skills", sk).get("label", sk))
		var heard := int(t.get("hd", 0)) == 1
		var tch = world.entities.get(int(t.get("tch", -1)))
		var why := Trip.set_refusal(world, defs, pc, "seek", sk)
		var sub := why if why != "" else ("Heard of %s at %s." % [tch.name if tch != null else "a teacher", _cap(String(t.nm))] if heard
				else "Nobody at home has heard of a teacher: asking at %s first." % _cap(String(t.nm)))
		sheet.compact({"icon": Pictures.skill(defs, sk), "words": label,
				"chips": [_walk_chip(int(t.d)), {"id": "realm", "text": _cap(String(t.nm)), "tone": "good" if heard else ""}],
				"enabled": why == "", "sub": sub, "title": label,
				"act": func():
					if _command({"type": "trip_set", "k": "seek", "to": sk}):
						_trip_stand_in = -1
						_open_band()})
	sheet.nav("Back", "", true, func(): _open_band())
	sheet.fit()


## 0.96: a search for a teacher, how it stands: "The band is at Sedgeham: Wilmot is teaching you
## Oaksinging (12 of 24 hours)", or what is wanted before they will, or where the band is headed.
func _seek_note(tr: Dictionary) -> String:
	var pc := world.pc_entity()
	var sk := String(tr.get("to", ""))
	var label := String(defs.get_def("skills", sk).get("label", sk)) if defs.has("skills", sk) else EventText._skill(defs, sk)   # (1.0: or a building's plan)
	var at := _cap(String(tr.get("nm", "")))
	var t = world.entities.get(int(tr.get("tch", -1)))
	match String(tr.get("stage", "set")):
		"set", "out":
			if t != null and int(tr.get("hd", 0)) == 1:
				return "For %s: %s teaches it at %s." % [label, t.name, at]
			return "For %s: asking at %s." % [label, at]
		"there":
			if t == null:
				return "The band is at %s." % at
			var need: float = float(defs.get_def("skills", sk).get("teaching_hours_to_unlock", 0.0))
			var got: float = float(pc.learning.get(sk, 0.0))
			var r: float = Social.opinion(world, t.id, pc.id)
			if got > 0.0 or (t.ai.has("commit") and String(t.ai.commit.get("kind", "")) == "teach" and int(t.ai.commit.get("for", -1)) == pc.id):
				if need <= 0.0:   # 1.0: a skill not taught-gated: learned by practice beside them
					return "The band is at %s: %s is teaching you %s." % [at, t.name, label]
				return "The band is at %s: %s is teaching you %s (%d of %d hours)." % [at, t.name, label, int(got), roundi(need)]
			if Social.bonds_between(world, t.id, pc.id, "friend").is_empty():
				return "The band is at %s: %s teaches %s to friends. They think %d of you; the band's work warms them." % [at, t.name, label, roundi(r)]
			return "The band is at %s: ask %s to teach you %s (Talk)." % [at, t.name, label]
	return ""


## The band's sheet: the trip, who's in it, the stand-in, Set out / Call it off (or, out, Go home).
func _band_sheet(g) -> void:
	var pc := world.pc_entity()
	var tr: Dictionary = Trip.state(g)
	var k := String(tr.get("k", ""))
	var stage := String(tr.get("stage", "set"))
	var at := Vector2i(int(tr.get("x", -1)), int(tr.get("y", -1)))
	var d: int = Combat.dist(pc.pos, at) if at.x >= 0 and pc.pos != null else 0
	var head := "%s · %s" % [String(TRIP_NAMES.get(k, "Trip")), _cap(String(tr.get("nm", "")))]
	var going: Array = Trip.people(world, g).filter(func(m): return m != pc)
	var where: String = {"set": "Gathering", "out": "On the way", "there": "There", "abroad": "Beyond the gate"}.get(stage, stage)
	# 0.91 (the designer: the top row "does nothing when tapped"): while the band gathers it changes
	# where it is going; once out it opens the band's status (members, what each is doing, orders)
	sheet.compact({"icon": _trip_icon(k), "words": head, "chips": [_walk_chip(d), {"id": "people", "text": "%d going" % going.size(), "tone": ""}],
			"sub": ("%s · tap to go somewhere else" % where) if stage == "set" else ("%s · tap for the band's status" % where) if _leading_out(pc) else where, "title": head,
			"enabled": stage == "set" or _leading_out(pc),
			"act": func():
				if stage == "set":
					_open_trip_targets(k, true)
				else:
					_open_band_status()})
	if k == "seek" and _seek_note(tr) != "":   # 0.96
		sheet.note(_seek_note(tr), Palette.TEXT, Pictures.skill(defs, String(tr.get("to", ""))))
	if stage == "abroad":
		var days: int = maxi(0, (int(tr.get("back", world.time)) - world.time + Clock.DAY - 1) / Clock.DAY)
		sheet.note("%s took it on through the gate. Back in about %d day%s." % [_and_list(going.map(func(m): return m.name)), days, "" if days == 1 else "s"], Palette.HEARTH)
		return
	if going.is_empty():
		sheet.note("Nobody yet." if stage == "set" else "You went alone.", Palette.TEXT)   # 0.82: who to ask is Help's
	for m in going:
		var mid: int = m.id
		var chips := [{"id": "belonging", "text": "%d" % roundi(Social.opinion(world, m.id, pc.id)), "tone": ""}]
		match k:
			"raid", "patrol", "explore":   # (0.92: explore too: what wakes in a ruin is fought)
				chips.append({"id": "melee", "text": "%.1f" % Threat.fighter(world, defs, m), "tone": ""})
			"hunt", "fish":
				chips.append({"id": "ranged", "text": str(int(float(m.skills.get("hunting", 0.0)))), "tone": ""})
			"forage":
				chips.append({"icon": Pictures.skill(defs, "foraging"), "text": str(int(float(m.skills.get("foraging", 0.0)))), "tone": ""})
			"trade":
				chips.append({"id": "esteem", "text": str(int(float(m.skills.get("social", 0.0)))), "tone": ""})
			"seek":   # 0.96: the work they would do for the host
				chips.append({"icon": Pictures.skill(defs, "foraging"), "text": str(int(float(m.skills.get("foraging", 0.0)))), "tone": ""})
			"prospect", "quarry":   # 0.96: who knows rock (sim/systems/prospect.gd; 1.2: a work party, sim/systems/parties.gd)
				chips.append({"icon": Pictures.skill(defs, "smithing"), "text": str(int(float(m.skills.get("smithing", 0.0)))), "tone": ""})
		var spec := {"icon": Pictures.figure(world, defs, m), "words": m.name, "chips": chips, "sub": Trip.why_not(world, defs, m, pc) if stage == "set" else "",
				"act": func(): _open_talk(world.entities[mid])}
		if stage == "set" and not CampBand.is_camp(defs, g):
			spec["side"] = {"text": "×", "act": func():
				if _command({"type": "trip_drop", "of": mid}):
					_open_band(), "title": "Let %s go" % m.name, "body": "They stay home."}
		sheet.compact(spec)
	if stage == "set":
		var fs: Array = Trip.who_comes(world, defs, pc)
		if (not fs.is_empty() or Trip.long_away(g)) and Trip.heads_home(world, defs, pc):   # (0.96: a search for a teacher leaves someone in charge even alone)
			var choices: Array = Trip.stand_in_choices(world, defs, pc, fs)
			var si = null
			for c in choices:
				if c.id == _trip_stand_in:
					si = c
			if si == null and not choices.is_empty():
				si = choices[0]
			if si != null:
				var Traits = load("res://sim/systems/traits.gd")
				sheet.compact({"icon": Pictures.figure(world, defs, si), "words": "In charge: %s" % si.name,
						"chips": [{"text": Traits.words(defs, si), "tone": ""}], "title": "Who minds home",
						"sub": "Decides for home while you're out, by their own nature.",
						"act": func(): _open_stand_in()})
		_take_kit_row(pc, true)   # 0.92.1: the player's kit, offered
		var why := Trip.out_refusal(world, defs, pc)
		var chips2 := [{"id": "people", "text": "%d with you" % fs.size(), "tone": ""}]
		if k in ["raid", "patrol"]:
			var theirs := _trip_odds_against(tr)
			if theirs > 0.0 or k == "raid":
				var o: float = Sally.odds(Sally.strength(world, defs, [pc] + fs), theirs)
				chips2.append({"text": "%d%%" % roundi(o * 100.0), "tone": "good" if o >= 0.6 else ("bad" if o < 0.4 else "")})
		sheet.compact({"icon": _trip_icon(k), "words": "Set out", "chips": chips2, "enabled": why == "",
				"sub": why if why != "" else ("%s with you." % _and_list(fs.map(func(f): return f.name)) if not fs.is_empty() else ("Alone, as far as the gate." if tr.has("far") else "Alone.")),   # 0.83.1: a far caravan alone
				"act": func():
					if _command({"type": "set_out", "stand_in": _trip_stand_in}):
						hud.toast(("Out on the %s: they keep with you. Talk → Band: Go home." if not fs.is_empty() else "Out on the %s, alone. Talk → Band: Go home.") % String(TRIP_NAMES.get(k, "trip")).to_lower(), Palette.TEXT, 6.0)
						sheet.close()})
		sheet.compact({"icon": Pictures.stat("safety"), "words": "Call it off", "act": func():
			if _command({"type": "trip_cancel"}):
				_open_band()})
		_camp_rows().permanent_row(g)   # 0.92: the band for good
		return
	var si_id := int(tr.get("si", -1))
	if si_id >= 0 and world.entities.has(si_id):
		sheet.note("%s minds home." % world.entities[si_id].name, Palette.MUTED, Pictures.figure(world, defs, world.entities[si_id]))
	_take_kit_row(pc, false)   # 0.92.1: out, still at home: the kit offered yet
	if _leading_out(pc):   # 0.79: the band's orders
		_order_rows(_open_band)
	sheet.compact({"icon": Pictures.stat("safety"), "words": "Go home", "chips": [{"id": "people", "text": "%d going" % going.size(), "tone": ""}],
			"sub": "Call it off: they go home.", "act": func():
				if _command({"type": "trip_cancel"}):
					hud.toast("Called off: they go home.", Palette.TEXT, 4.0)
				sheet.close()})


## 0.92.1 (the designer: "kit for the player is offered, never automatic"; sim/systems/trip_kit.gd):
## "Take kit from home", what the villagers' rule would draw for you as chips (food as days, each
## other piece its icon and count). While gathering it is always there (red at the foot when it
## can't be done); once out only while it can.
func _take_kit_row(pc, gathering: bool) -> void:
	var why: String = TripKit.refusal(world, defs, pc)
	if why == "You took your kit.":
		return
	var got: Dictionary = TripKit.offer(world, defs, pc) if why == "" else {}
	if why == "" and got.is_empty():
		why = "Nothing to spare."
	if why != "" and not gathering:
		return
	sheet.compact({"icon": Pictures.stat("load"), "words": "Take kit from home", "chips": _kit_offer_chips(got), "enabled": why == "",
			"note": why, "note_colour": Palette.WHY, "title": "Take kit from home",
			"sub": why if why != "" else "What a villager would draw for this trip from home's stores: food for the days out, and by the trip a weapon, a tool, or a light. Home keeps a week's food for those staying, and its last weapon.",
			"act": func():
				if _command({"type": "take_kit"}):
					hud.toast("Kit taken from home: %s." % _kit_words(TripKit.of(pc)), Palette.TEXT, 5.0)
					_open_band()})


## The chips for a kit ({item: n}): its food as days (a day's eating a day), then each other piece.
func _kit_offer_chips(kit: Dictionary) -> Array:
	var out := []
	var food := 0.0
	var ids: Array = kit.keys()
	ids.sort()
	for item in ids:
		food += float(defs.get_def("items", String(item)).get("properties", {}).get("nutrition", 0.0)) * int(kit[item])
	if food > 0.0:
		out.append({"id": "food", "text": "%.1fd" % (food / maxf(1.0, Raids.per_day_food(defs))), "tone": ""})
	for item in ids:
		if float(defs.get_def("items", String(item)).get("properties", {}).get("nutrition", 0.0)) > 0.0:
			continue
		out.append({"icon": UI.icon(defs, String(item)), "text": str(int(kit[item])), "tone": "",
				"title": String(defs.get_def("items", String(item)).get("label", item))})
	return out


func _kit_words(kit: Dictionary) -> String:
	var ids: Array = kit.keys()
	ids.sort()
	return ", ".join(ids.map(func(i): return defs.count_words(String(i), int(kit[i]))))


## 0.79: band orders (sim/systems/orders.gd) -------------------------------------------------

const ORDER_NAMES := {"follow": "Follow me", "feed": "Feed yourselves", "camp": "Make camp here", "break": "Break camp",
		"wait": "Wait here", "free": "Free time", "board": "Take to the boats"}
const ORDER_HOW := {   # (the long-press words; 0.99: as the designer's Text Review left them)
	"follow": "Follow me: they keep near you, eat from their packs, and sleep when you do.",
	"feed": "Feed yourselves: they follow, eat and drink from their packs, and gather food near you when their packs run short.",
	"camp": "Make camp here: tents pitched about you, a campfire laid and kept, and by night one keeps watch while the rest sleep.",
	"break": "Break camp: each strikes their tent into their pack, then they follow you on.",
	"wait": "Wait here: they stay where you are now, eat from their packs, and sleep here till you come back for them.",
	"free": "Free time until called: their own time, within call of here.",
	"board": "Take to the boats: they board the boats moored near you, a helm and its crew to each, and sail after your boat.",
}
## 0.99 (text_review_applied): a held order's toast is shorter than its long-press words (the
## designer's Text Review chose each apart).
const ORDER_TOAST := {
	"follow": "Follow me: they keep near you, eat from their packs, and sleep when you do.",
	"feed": "Feed yourselves: they follow, eat, and drink from their packs, and gather food near you.",
	"camp": "Make camp here: tents pitched about you, a campfire laid, and by night one keeps watch while the rest sleep.",
	"break": "Break camp: each strikes their tent into their pack, then they follow you on.",
	"wait": "Wait here: they stay where you are now, eat from their packs, and sleep here till you come back for them.",
	"free": "Free time until called: their own time, within call of here.",
	"board": "Take to the boats: they board the boats near you, and sail after your boat. They step ashore when you do.",
}
const ORDER_ICONS := {"follow": "people", "feed": "food", "camp": "rest", "break": "load", "wait": "time", "free": "mood", "board": "water"}
var _orders_at := -1   # the minute the quick row was last brought up to date


## Leading a band out with somebody following.
func _leading_out(pc) -> bool:
	return pc != null and pc.ai.has("sally") and not Orders.following(world, pc).is_empty()


## The quick row: shown while leading a band out (not asleep), the order in force lit, brought up
## to date once a game minute.
func _orders_watch(pc) -> void:
	var on: bool = not _sleeping and _leading_out(pc)
	hud.show_band_status(on or (not _sleeping and CampBand.led_by(world, defs, pc) != null))   # 0.91: the band status button under Menu (0.92: a band for good's too)
	if not on:
		if hud.orders_row.visible or _orders_at >= 0:
			hud.show_orders(false, "")
			_orders_at = -1
		return
	if _orders_at == world.time / 60:
		return
	_orders_at = world.time / 60
	var able := {}
	for o in Orders.ORDERS:
		able[o] = Orders.refusal(world, defs, pc, o) == ""
	hud.show_orders(true, Orders.word(pc), able)


## 0.91 (the designer: "a Band Status icon button top right, under the menu; it opens a full-screen
## sheet showing each member's needs and current action, plus the current orders"): the order in
## force first (the fold of orders, lit), then each of the band: their needs as chips, what they're
## doing. Full height. View only.
func _open_band_status() -> void:
	var pc := world.pc_entity()
	var camp = CampBand.led_by(world, defs, pc) if pc != null else null   # 0.92: a band for good has a status at camp too
	if pc == null or (not _leading_out(pc) and camp == null):
		return
	_stop_time()
	sheet.open("Band status")
	if camp != null:
		_camp_rows().status_rows(camp)
	if not _leading_out(pc):
		sheet.nav("Your band", "", true, func(): _open_band())
		sheet.hold_height(1.0)
		sheet.fit(1.0)
		return
	var g = Trip.band_of(world, pc)
	if g != null:
		var tr: Dictionary = Trip.state(g)
		var k := String(tr.get("k", ""))
		sheet.note("%s · %s" % [String(TRIP_NAMES.get(k, "Trip")), _cap(String(tr.get("nm", "")))], Palette.TEXT, _trip_icon(k))
	var now := Orders.word(pc)
	sheet.heading("Orders")
	sheet.compact({"icon": Pictures.stat(String(ORDER_ICONS.get(now, "people"))), "words": String(ORDER_NAMES.get(now, "Follow me")),
			"chips": [{"text": "now", "tone": "good"}], "sub": String(ORDER_HOW.get(now, "")), "act": func(): pass})
	_order_rows(_open_band_status)
	var fs: Array = Orders.following(world, pc)
	sheet.heading("The band (%d)" % fs.size())
	for m in fs:
		var mid: int = m.id
		var chips := []
		for need in ["food", "water", "rest"]:
			if not m.needs.has(need):
				continue
			var st: Dictionary = Needs.stage_of(defs, m, need)
			chips.append({"id": need, "text": "%d" % int(float(m.needs[need])), "tone": "" if st.is_empty() else ("bad" if st.get("effects", {}).has("capacity") else "")})
		if m.hp_max > 0 and m.hp < m.hp_max:
			chips.append({"id": "hp", "text": "%d/%d" % [int(m.hp), int(m.hp_max)], "tone": "bad" if m.hp * 2 < m.hp_max else ""})
		chips.append_array(_trip_kit_chips(m))   # 0.92: what they drew from home for the trip
		sheet.compact({"icon": Pictures.figure(world, defs, m), "words": m.name, "chips": chips, "sub": _doing_words(m),
				"note": _doing_words(m).trim_suffix("."), "note_colour": Palette.NOTE,
				"act": func(): _open_talk(world.entities[mid])})
	sheet.nav("Your band", "", true, func(): _open_band())
	sheet.hold_height(1.0)
	sheet.fit(1.0)


## 0.92 (sim/systems/trip_kit.gd): what `m` drew from home for the trip, an item chip each (its icon
## and how many), held to tell what it is.
func _trip_kit_chips(m) -> Array:
	var out := []
	var kit: Dictionary = TripKit.of(m)
	var ids: Array = kit.keys()
	ids.sort()
	for item in ids:
		var n := int(kit[item])
		if n <= 0 or not defs.has("items", String(item)):
			continue
		var label := String(defs.get_def("items", String(item)).get("label", item))
		out.append({"icon": UI.icon(defs, String(item)), "text": str(n), "tone": "", "title": label,
				"body": "Drew %s from home for the trip." % defs.count_words(String(item), n)})
	return out


## Order `o` given (the quick row, the sheets).
func _give_order(o: String) -> bool:
	if not _command({"type": "order", "o": o}):
		return false
	var n: int = Orders.following(world, world.pc_entity()).size()
	hud.toast("%s: %s." % [String(ORDER_NAMES.get(o, o)), _order_gist(o, n)], Palette.TEXT, 4.0)
	_orders_at = -1
	return true


## 0.91 (the designer: '"Feed yourselves - they gathers food" is wrong'): the band takes a verb for
## one ("the band keeps"), the one who follows you is "they" and takes it for many ("they keep").
func _order_gist(o: String, n: int) -> String:
	var one := n != 1   # the band: a verb for one
	var they := "the band" if one else "they"
	match o:
		"follow": return "%s %s near you" % [they, "keeps" if one else "keep"]
		"feed": return "%s %s food when packs run short" % [they, "gathers" if one else "gather"]
		"camp": return "tents, a fire, and a watch"
		"break": return "tents back into packs"
		"wait": return "%s %s here" % [they, "waits" if one else "wait"]
		"free": return "%s own time, within call" % ("the band's" if one else "their")
		"board": return "%s %s to the boats near you" % [they, "takes" if one else "take"]
	return ""


## The six orders as rows: the one in force marked, the rest with what they do or why not.
func _order_rows(after: Callable) -> void:
	var pc := world.pc_entity()
	var now := Orders.word(pc)
	# 0.83.3 (the designer: "Make band orders collapsed into a group"): one fold, the order in force in
	# its words; inside, that order, then what can be ordered, then what can't (with why) at the foot
	var cant := Orders.ORDERS.filter(func(o): return o != now and Orders.refusal(world, defs, pc, String(o)) != "")
	var can := Orders.ORDERS.filter(func(o): return not o in cant and o != now)
	sheet.begin_fold("Orders · %s" % String(ORDER_NAMES.get(now, "Follow me")), "band:orders")
	for o in ([now] if now in Orders.ORDERS else []) + can + cant:
		var word: String = o
		var why := Orders.refusal(world, defs, pc, word)
		var lit: bool = word == now
		var spec := {"icon": Pictures.stat(String(ORDER_ICONS.get(word, "people"))), "words": String(ORDER_NAMES[word]),
				"sub": _cap(String(ORDER_HOW[word]).get_slice(": ", 1)) if lit or why == "" or word == "camp" else why,
				"more": String(ORDER_HOW[word]), "enabled": lit or why == "",
				"act": func():
					if not lit and _give_order(word):
						after.call()}
		if lit:
			spec["chips"] = [{"text": "now", "tone": "good"}]
		sheet.compact(spec)
	sheet.end_fold()


## The strength a raid or patrol goes against (a village's fighters, a band's), 0 if none.
func _trip_odds_against(tr: Dictionary) -> float:
	var to := String(tr.get("to", ""))
	if to.begins_with("band:"):
		var band = world.entities.get(int(to.trim_prefix("band:")))
		return Sally.strength(world, defs, Groups.members(world, band)) if band != null and band.alive else 0.0
	if String(tr.get("k", "")) == "raid" and world.place_ids.has(to):
		return Trouble.night_strength(world, defs, to, false)
	return 0.0


## Who minds home: the household who could, steadiest first.
func _open_stand_in() -> void:
	var pc := world.pc_entity()
	sheet.open("Who minds home")
	sheet.note("They answer for home while you're out, by their nature: the timid pay a band off, the bold fight.", Palette.MUTED)
	var Traits = load("res://sim/systems/traits.gd")
	var choices: Array = Trip.stand_in_choices(world, defs, pc, Trip.who_comes(world, defs, pc))
	for i in choices.size():
		var c = choices[i]
		var cid: int = c.id
		sheet.compact({"icon": Pictures.figure(world, defs, c), "words": c.name + (" · steadiest" if i == 0 else ""),
				"chips": [{"text": Traits.words(defs, c), "tone": ""}, {"text": "WIL %d" % int(c.attributes.get("willpower", 10)), "tone": ""}],
				"act": func():
					_trip_stand_in = cid
					_open_band()})
	sheet.nav("Back", "", true, func(): _open_band())
	sheet.fit()


## Talk: ask them to join your band (with your trip set), or, of the band, let them go.
func _join_rows(who, near: bool) -> void:
	var pc := world.pc_entity()
	var g = Trip.band_of(world, pc)
	if g == null and who != pc and who.alive and Parties.party_led_by(world, who) != null:   # 1.2: their work party (sim/systems/parties.gd)
		var who_id: int = who.id
		var why := Parties.join_refusal(world, defs, pc, who)
		sheet.compact({"icon": _trip_icon("quarry"), "words": "Join their work party", "enabled": why == "",
				"sub": why if why != "" else _cap(String(Trip.state(Parties.party_led_by(world, who)).get("nm", ""))) + ".",
				"title": "Join %s's work party" % who.name, "act": func():
					if _command({"type": "join_party", "of": who_id}):
						hud.toast("With %s's work party." % world.entities[who_id].name, Palette.GOOD, 4.0)
					_open_talk(world.entities[who_id])})
		return
	if g == null or who == pc or not who.alive or who.kind != "person" or not Trip.leads(world, pc):
		return
	var tr: Dictionary = Trip.state(g)
	var k := String(tr.get("k", ""))
	var who_id: int = who.id
	if Trip.band_of(world, who) == g:
		sheet.note("With your band.", Palette.GOOD, _trip_icon(k))
		return
	if String(tr.get("stage", "")) != "set":
		return
	var why := Trip.ask_refusal(world, defs, pc, who)
	sheet.compact({"icon": _trip_icon(k), "words": "Join my band?", "chips": [{"id": "belonging", "text": "%d" % roundi(Social.opinion(world, who.id, pc.id)), "tone": ""}],
			"enabled": why == "", "sub": why if why != "" else "%s · %s." % [String(TRIP_NAMES.get(k, "Trip")), _cap(String(tr.get("nm", "")))],
			"title": "Ask %s to join your band" % who.name, "act": func():
				if _command({"type": "ask_join", "of": who_id}):
					var ev := _last_event("trip_asked")
					var yes: bool = int(ev.get("data", {}).get("yes", 0)) == 1
					hud.toast("%s: %s · %s" % [world.entities[who_id].name, "yes" if yes else "no", String(ev.get("data", {}).get("why", ""))], Palette.GOOD if yes else Palette.TEXT, 5.0)
				_open_talk(world.entities[who_id])})


# --- 0.80: orders to a band sent to help (sim/systems/defend.gd) ------------------------------

const AID_NAMES := {"follow": "Follow me", "defend": "Defend %s", "home": "Go home"}
const AID_HOW := {
	"follow": "Follow me: they keep with you, come out when you go out, fight beside you, and take their place in your formation.",
	"defend": "Defend: they wait by the stores and fight when the band strikes.",
	"home": "Go home: they leave for home. Their word to you is kept. If sent home before the band strikes, they think a little less of you for the wasted walk.",
}
const AID_SAYS := {"follow": "They keep with you and fight beside you.", "defend": "They wait by the stores for the band.", "home": "They go home, their word kept."}
const AID_ICONS := {"follow": "people", "defend": "safety", "home": "load"}
const AID_HINT := "They take your orders."


## Talk: `who` is of a band sent to help your place: its orders, under a heading.
func _aid_talk(who) -> void:
	var g = Defend.aid_band_of(world, who)
	if g == null or not Defend.aid_for(world, world.pc_entity()).has(g):
		return
	_aid_rows(g, func(): _open_talk(world.entities[who.id]))


## The three orders for aid band `g`, the one in force marked.
func _aid_rows(g, after: Callable) -> void:
	var pc := world.pc_entity()
	var tr: Dictionary = Trip.state(g)
	var l = Trip.leader(world, g)
	var n: int = 1 + Orders.following(world, l).size() if l != null else 0
	var now := Defend.aid_word(world, g)
	var cmd = Defend.aid_commander(world, g)
	var home := _mid_place(String(tr.get("to", "")))
	var gid: int = g.id
	sheet.heading("Sent from %s · %d" % [_mid_place(String(tr.get("p", ""))), n])
	if cmd != null and cmd != pc:
		sheet.note("Following %s." % cmd.name, Palette.MUTED)
	for o in Defend.AID_ORDERS:
		var word: String = o
		var why := Defend.aid_refusal(world, defs, pc, gid, word)
		var lit: bool = (word == "follow" and cmd == pc) or (word == "defend" and cmd == null)
		var said: String = String(AID_NAMES[word]) % home if word == "defend" else String(AID_NAMES[word])
		var spec := {"icon": Pictures.stat(String(AID_ICONS.get(word, "people"))), "words": said,
				"sub": String(AID_SAYS[word]) if lit or why == "" else why,
				"more": String(AID_HOW[word]), "enabled": lit or why == "", "title": said,
				"act": func():
					if lit or not _command({"type": "order", "o": word, "band": gid}):
						return
					hud.toast("%s: %s." % [said, {"follow": "they keep with you", "defend": "back to the stores", "home": "they go home"}.get(word, "")], Palette.TEXT, 4.0)
					if word == "home":
						sheet.close()
					else:
						after.call()}
		if lit:
			spec["chips"] = [{"text": "now", "tone": "good"}]
		sheet.compact(spec)
	sheet.end_fold()


# --- 0.69: pacts and the Realm (sim/systems/pacts.gd) -------------------------------------------

var _pact_tithe := 10   # the tithe picked on the "are you sure" sheet (5..25)


func _pact_icon(kind: String) -> Texture2D:
	match kind:
		"alliance", "ally":
			return Pictures.stat("belonging")
		"demand":
			return Pictures.stat("melee")
		"ask":
			return Pictures.stat("safety")
	return Pictures.stat("block")


## Words for a pact seen from `place`: "Protects Brackenford", "Protected by Eastmere", "Allied with...".
func _pact_words(p: Dictionary, place: String) -> String:
	var o := _mid_place(Pacts.other(p, place))
	if String(p.kind) == "alliance":
		return "Allied with %s" % o
	return ("Protects %s" if String(p.a) == place else "Protected by %s") % o


## A place's name mid-sentence: "the hermitage".
func _mid_place(id: String) -> String:
	var l := Places.label(world, id)
	return ("the " + l.substr(4)) if l.begins_with("The ") else l


## The pact's chips: tithe, days to the next, standing, threats near the protected side.
func _pact_chips(p: Dictionary) -> Array:
	var out := []
	if String(p.kind) == "protection":
		out.append({"icon": UI.icon(defs, "coin") if defs.has("items", "coin") else null, "text": "%d%%" % int(p.tithe), "tone": "bad" if int(p.tithe) >= 20 else ""})
		var days: int = maxi(0, ceili(float(int(p.next_due) - world.time) / float(Clock.DAY)))
		out.append({"id": "time", "text": "%dd" % days, "tone": ""})
	var st := int(p.get("standing", 0))
	out.append({"id": "esteem", "text": Rows.signed(st), "tone": "good" if st > 0 else ("bad" if st < 0 else "")})
	var thr: Array = Pacts.threats(world, String(p.b)) + (Pacts.threats(world, String(p.a)) if String(p.kind) == "alliance" else [])
	if not thr.is_empty():
		out.append({"id": "melee", "text": str(thr.size()), "tone": "bad"})
	return out


## The same, as the sheet's word chips ("Tithe 15%"): sheet.chips draws no pictures.
func _pact_pills(p: Dictionary) -> Array:
	var out := []
	if String(p.kind) == "protection":
		out.append({"text": "Tithe %d%%" % int(p.tithe), "colour": Palette.DANGER if int(p.tithe) >= 20 else Palette.TEXT})
		out.append({"text": "Next %dd" % maxi(0, ceili(float(int(p.next_due) - world.time) / float(Clock.DAY)))})
	var st := int(p.get("standing", 0))
	out.append({"text": "Standing %s" % Rows.signed(st), "colour": Palette.GOOD if st > 0 else (Palette.DANGER if st < 0 else Palette.TEXT),
			"title": "Standing", "body": "How the protected (or allied) side feels about the pact, -100 to 100: a light tithe and word kept raise it; a heavy tithe, threats, and broken word lower it. Low, they may throw it off."})
	var thr: Array = Pacts.threats(world, String(p.b)) + (Pacts.threats(world, String(p.a)) if String(p.kind) == "alliance" else [])
	if not thr.is_empty():
		out.append({"text": "Threats %d" % thr.size(), "colour": Palette.DANGER})
	return out


## 0.72 (playtest: "do a notification history button somewhere"): the bell beside the status line:
## every toast kept (`hud.history`, the last HUD.HISTORY_MOST, in memory only), newest first, under
## the day it came, each with the game's time.
func _open_history() -> void:
	hud.mark_read()   # 0.91: the bell empty again
	sheet.open("Notifications")
	var cal: Dictionary = defs.config.calendar
	if not hud.fight_lines.is_empty():   # 0.80: the last fight's log stays to be read after it
		sheet.nav("The last fight", "What you did, what was done to you, and who fell, line by line.", true, func(): _open_fight_log())
	var shown := hud.history.duplicate()
	shown.reverse()
	if shown.is_empty():
		sheet.note("Nothing yet.", Palette.MUTED)
	var day := -1
	for h in shown:
		var t := int(h.t)
		var d := Clock.day(t)
		if d != day:
			day = d
			sheet.heading("Today" if d == Clock.day(world.time) else "%s, day %d · Year %d" % [Clock.season(t, cal).capitalize(), Clock.day_of_season(t, cal), Clock.year(t, cal)])
		var line := HBoxContainer.new()
		line.add_theme_constant_override("separation", 8)
		line.set_meta("history", String(h.text))
		var when := UI.label("%02d:%02d" % [Clock.hour(t), Clock.minute(t)], 12, Palette.MUTED)
		when.autowrap_mode = TextServer.AUTOWRAP_OFF
		when.custom_minimum_size = Vector2(UI.px(40), 0)
		when.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
		line.add_child(when)
		var c: Color = h.colour
		var words := UI.label(String(h.text) + ((" (×%d)" % int(h.n)) if int(h.n) > 1 else ""), 14, Palette.TEXT if c == Palette.ON_MAP else c)
		words.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		line.add_child(words)
		sheet.add(line)
	sheet.fit()


## 0.80 (the designer: "the fight log, plus a Notifications button that opens the log's history"):
## the bell on the fight's screen opens this: the fight's lines, newest first, each with its time (the
## log shows only what you do, what is done to you, and who of either side is slain, and by whom).
func _open_fight_log() -> void:
	sheet.open("Fight log")
	var lines := hud.this_fight()
	if lines.is_empty():
		lines = hud.fight_lines.filter(func(l): return int(l.fight) == int(hud.fight_lines[hud.fight_lines.size() - 1].fight)) if not hud.fight_lines.is_empty() else []
	lines = lines.duplicate()
	lines.reverse()
	if lines.is_empty():
		sheet.note("Nothing yet.", Palette.MUTED)
	for h in lines:
		var t := int(h.t)
		var line := HBoxContainer.new()
		line.add_theme_constant_override("separation", 8)
		line.set_meta("fight_log", String(h.text))
		var when := UI.label("%02d:%02d" % [Clock.hour(t), Clock.minute(t)], 12, Palette.MUTED)
		when.autowrap_mode = TextServer.AUTOWRAP_OFF
		when.custom_minimum_size = Vector2(UI.px(40), 0)
		when.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
		line.add_child(when)
		var words := UI.label(String(h.text), 14, h.colour)
		words.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		line.add_child(words)
		sheet.add(line)
	sheet.nav("All notifications", "", true, func(): _open_history())
	sheet.fit()


## Realm (0.72: the button over Pack; it was Menu → Realm): every pact, the village's own first (who, kind, tithe, next due, standing, threats).
func _open_realm() -> void:
	var pc := world.pc_entity()
	var home := Places.home_id(world, pc)
	sheet.open("Realm")
	var mine := Pacts.of(world, home) if home != "" else []
	var heads: bool = home != "" and Pacts.player_heads(world, defs, home)
	# 0.82 (the designer: "Realm / Bands: all that text man. Use more icons and colour"; "No how-to
	# text on screens"): who makes the pacts is a chip; how a pact is made is Help's (Fealty)
	if home == "":
		sheet.note("You have no village.", Palette.MUTED)
	else:
		sheet.chips([{"text": ("You head %s" % Places.mid(world, home)) if heads else ("%s's head makes its pacts" % Places.label(world, home)),
				"colour": Palette.HEARTH if heads else Palette.TEXT, "title": "Pacts", "body": "Pacts are made by a village's head: talk to another village's head to offer one, ask for one, or demand one. Help → Pacts and fealty has the rest."}])
	_found_card().realm_row()   # 0.83: "Found a village here", while where you sleep would make one
	_realm_home(home)   # 0.85: your own village at a glance, and its roster
	sheet.heading("Pacts" if home != "" else "Yours")
	if mine.is_empty():
		sheet.note("No pacts.", Palette.MUTED)
	for p in mine:
		_realm_row(p, home)
	var rest := Pacts.all(world).filter(func(p): return not mine.has(p))
	if not rest.is_empty():
		sheet.heading("Elsewhere")
		for p in rest:
			_realm_row(p, String(p.a))
	_realm_borders(home)
	_realm_bands(home)
	_realm_villages(home)
	sheet.nav("Map", "Pact lines; protected villages tinted.", true, func():
		sheet.close()
		menu.hide()
		minimap.toggle(), "", Pictures.stat("range"))
	sheet.fit()


## 0.85 (the designer: "show the player's village: population (adults/children), the head, its
## bent/drive in plain words... its covenant, food days, and defences"): your own village at the top
## of Realm, a row each, read from what the other sheets already read (Places.members and
## Children.of_home, Places.head_of, Bent.top, Covenant.words, Places.food_days, Buildings.at_home's
## walls and towers, Trouble.fighters and keeps_watch). Its drive is said in plain words
## (`DRIVE`), never the theme's label or folk word, as a covenant never names its way. The people
## row opens the roster (`_open_roster`). Nothing is worked out that a sheet didn't already.
const DRIVE := {
	"farming": "lives by the plough and the herd, and wants full barns",
	"mercantile": "lives to strike a good bargain and see coin change hands",
	"warlike": "keeps its blades sharp and its watch posted",
	"magic": "holds the old arts dear and teaches its spells freely",
	"anti_magic": "wants no spell cast within its bounds",
	"hearth": "looks after its own, and any stranger at the door",
	"mining": "digs, quarries, and hammers metal, and would sooner clear a wood than plant one",
	"hunting": "lives by bow and snare, and leaves the trees standing",
	"pious": "keeps a day set aside for the gods",
	"fishing": "lives by net and line, and keeps its boats and drying racks busy",   # 1.2: the three ways of their own
	"herding": "lives by its flocks and cattle, and wants open grazing",
	"weaving": "spins, weaves, and sews, and wants wool and flax coming in",
}


## The drive of a village in plain words: "Lives by the plough and the herd, and wants full barns;
## also keeps its blades sharp and its watch posted." ("" when nothing stands out).
func drive_words(place_id: String) -> String:
	var bits := PackedStringArray()
	for th in Bent.top(world, defs, place_id, 2):
		if DRIVE.has(th):
			bits.append(String(DRIVE[th]))
	if bits.is_empty():
		return ""
	return _cap(bits[0]) + ((("; also " + bits[1]) if bits.size() > 1 else "") + ".")


func _realm_home(home: String) -> void:
	if home == "" or Places.is_group_home(home) or not world.place_ids.has(home):
		return
	var nm := _cap(Villages.name_of(world, home))
	sheet.heading(nm)
	var grown: Array = Places.members(world, home)
	var kids: Array = Children.of_home(world, home)
	var head = Places.head_of(world, defs, home)
	var head_w := ("You head it" if int(head.id) == int(world.pc) else "%s heads it" % head.name) if head != null else "Nobody heads it yet"
	sheet.compact({"icon": Pictures.stat("people"), "words": "People",
			"chips": [{"id": "people", "text": "%d grown" % grown.size()}, {"text": "%d child%s" % [kids.size(), "" if kids.size() == 1 else "ren"]}],
			"note": head_w, "note_colour": Palette.NOTE,
			"sub": "%d grown and %d child%s. %s. Tap for everyone, with what they carry and how they fight." % [grown.size(), kids.size(), "" if kids.size() == 1 else "ren", head_w],
			"act": func(): _open_roster(home)})
	if head != null and int(head.id) == int(world.pc):   # 0.85: stand down by choice; the village chooses again (sim/systems/trouble.gd)
		var sd: String = Trouble.step_down_refusal(world, defs, world.pc_entity())
		var nxt = Trouble.successor(world, defs, home, head) if sd == "" else null
		sheet.action("Step down as head", sd if sd != "" else "%s would choose again: %s, as it stands." % [nm, nxt.name], sd == "", func():
			_confirm("Step down as head?", "%s would choose its head again, the usual way: %s stands best with the others now. You'd stay a villager." % [nm, nxt.name], "Step down", func():
				if _command({"type": "step_down"}):   # (your own doing: said here, as the command's events aren't announced)
					var now = Places.head_of(world, defs, home)
					hud.toast("You stood down as head of %s; %s heads it now." % [nm, now.name if now != null else "someone else"], Palette.TEXT, 6.0)))
	var dw := drive_words(home)
	sheet.note("Its drive · " + (dw if dw != "" else "No one way of life above the rest."), Palette.TEXT)
	# 0.93: its naming culture (Tongues, preloaded above)
	sheet.note("Its culture · %s: its people are named in the %s way." % [Tongues.label(defs, Tongues.of_place(world, defs, home)), Tongues.label(defs, Tongues.of_place(world, defs, home))], Palette.TEXT)
	var cw: String = Covenant.words(world, home)
	sheet.note("Its covenant · " + (cw if cw != "" else "None kept."), Palette.HEARTH if cw != "" else Palette.MUTED)
	var fd: Dictionary = Places.food_days(world, defs, home, Raids.per_day_food(defs), true)
	var days := float(fd.days)
	sheet.compact({"icon": Pictures.stat("food"), "words": "Food",
			"chips": [{"id": "food", "text": _food_days_words(days), "tone": "good" if days >= 5.0 else ("" if days >= 2.0 else "bad")}, {"id": "people", "text": "×%d" % int(fd.people)}],
			"sub": ("No food in the stores for the %d who live there." % int(fd.people)) if days <= 0.0 else "Food for about %s for the %d who live there, every store counted together." % [_days_words(days), int(fd.people)],
			"act": func(): pass})
	var area := Places.area(world, home)
	var walls: int = Buildings.at_home(world, defs, area, "defence").size()
	var towers: int = Buildings.at_home(world, defs, area, "watch").size()
	var fighters: Array = Trouble.fighters(world, defs, home)
	var armed: int = Bands.armed(defs, fighters.map(func(x): return x[1]))
	var watch: bool = Trouble.keeps_watch(world, home)
	var bits := PackedStringArray()
	bits.append("%d stretch%s of wall" % [walls, "" if walls == 1 else "es"])
	bits.append("%d watchtower%s" % [towers, "" if towers == 1 else "s"])
	bits.append("%d who can fight, %d of them armed" % [fighters.size(), armed])
	if watch:
		bits.append("a watch kept at night")
	sheet.compact({"icon": Pictures.stat("safety"), "words": "Defences",
			"chips": [{"id": "melee", "text": "%d/%d" % [armed, fighters.size()], "tone": "bad" if armed == 0 else ""}, {"id": "block", "text": str(walls)}, {"id": "range", "text": str(towers)}]
					+ ([{"text": "watch", "tone": "good"}] if watch else []),
			"sub": _cap(Work.list_words(Array(bits))) + ".", "act": func(): pass})


## 0.85 (the designer: "a roster of everyone in the village: one row each with their gear
## (weapon/armour icons) and their fighting stance, tap to Talk/inspect if they're in sight"):
## the grown first (the head, then by id), then the children. A row: their picture, their name,
## what they'd fight with (the weapon in hand's picture, a ranged one's, a shield's; armour as a
## number) and their stance (the intent's picture and the method). In sight (on the map, tier 1)
## a tap opens Talk (a child's sheet); out of sight the row says so.
func _open_roster(home: String) -> void:
	_stop_time()
	var nm := _cap(Villages.name_of(world, home))
	sheet.open("Everyone · %s" % nm)
	var head = Places.head_of(world, defs, home)
	var grown: Array = Places.members(world, home).duplicate()
	grown.sort_custom(func(a, b): return (head != null and a == head and b != head) or ((head == null or (a != head and b != head)) and a.id < b.id))
	sheet.back_to("Back to Realm", _open_realm)
	sheet.heading("Grown (%d)" % grown.size())
	for e in grown:
		_roster_row(e, home, head)
	var kids: Array = Children.of_home(world, home)
	if not kids.is_empty():
		sheet.heading("Children (%d)" % kids.size())
		for c in kids:
			_roster_row(c, home, head)
	sheet.fit()


## The roster's chips for someone: [weapon][ranged][shield] [armour N] [intent] method.
func roster_chips(e) -> Array:
	if e.kind == "child":
		return _child_chips(e)
	var chips := []
	var hand: Dictionary = Arms.hand(defs, e, "melee")
	if String(hand.get("item", "")) != "":
		chips.append({"icon": UI.icon(defs, String(hand.item)), "text": ""})
	else:
		chips.append({"id": "melee", "text": "fists", "tone": ""})
	var shot: Dictionary = Arms.hand(defs, e, "ranged")
	if String(shot.get("item", "")) != "":
		chips.append({"icon": UI.icon(defs, String(shot.item)), "text": ""})
	var sh: Dictionary = Arms.shield(defs, e)
	if String(sh.get("item", "")) != "":
		chips.append({"icon": UI.icon(defs, String(sh.item)), "text": ""})
	chips.append({"id": "armour", "text": str(Needs.carried_armour(defs, e)), "tone": ""})
	var st: Dictionary = e.stance if e.stance is Dictionary else {}
	var intent := String(st.get("intent", "defensive"))
	chips.append({"id": "intent_" + intent if Pictures.stat("intent_" + intent) != null else "melee", "text": _stance_label("methods", String(st.get("method", "melee"))), "tone": ""})
	return chips


func _roster_row(e, home: String, head) -> void:
	var you: bool = int(e.id) == int(world.pc)
	var in_sight: bool = not you and e.alive and int(e.tier) == 1 and e.pos != null
	var age := int(Children.years(world, defs, e)) if e.kind == "child" else int((world.time - e.born) / Clock.year_seconds(defs.config.calendar))
	var words: String = ("You" if you else String(e.name)) + (" · head" if head != null and e == head else "")
	var gear := ""
	if e.kind != "child":
		var st: Dictionary = e.stance if e.stance is Dictionary else {}
		var hand: Dictionary = Arms.hand(defs, e, "melee")
		gear = "%s, armour %d. Fights %s · %s." % [("Carries " + EventText._a_thing(defs, String(hand.item))) if String(hand.get("item", "")) != "" else "Bare-handed",
				Needs.carried_armour(defs, e), _stance_label("intents", String(st.get("intent", "defensive"))), _stance_label("methods", String(st.get("method", "melee")))]
	var one = e
	var where := "In sight." if in_sight else ("That's you." if you else "Out of sight.")
	sheet.compact({"icon": Pictures.figure(world, defs, e), "words": words, "chips": roster_chips(e),
			"enabled": in_sight, "note": ("%d · %s" % [age, where]), "note_colour": Palette.NOTE if in_sight else Palette.MUTED, "why": "",
			"sub": ("%s, %d. %s %s" % [String(e.name), age, gear, "Tap to talk." if in_sight else where]).strip_edges(),
			"act": func(): _tapped_who(one)})


## 0.72 (playtest: "Would be nice if in the Realms menu I could get a summary of what I've learned
## about other villages in news - they hate magic, how many people live there, how prosperous they
## are, etc."): every other village the household has heard of or seen, freshest word first, by
## what it knows (sim/systems/known.gd): its ways, its people, how well off, trouble lately. A tap
## for the rest and how old each piece is.
func _realm_villages(home: String) -> void:
	var list: Array = Known.villages(world, defs, home)
	if list.is_empty():
		return
	sheet.heading("Villages: what you've heard")
	for pid in list:
		var s: Dictionary = Known.summary(world, defs, pid)
		var k: Dictionary = Known.of(world, pid)
		var chips := []
		if k.has("n"):
			chips.append({"id": "people", "text": str(int(k.n))})
		if String(s.trouble) != "":
			chips.append({"id": "hurt", "text": "!", "tone": "bad"})
		var sub := String(s.line)
		if String(s.trouble) != "":
			sub += "\n" + String(s.trouble) + "."
		var place := String(pid)
		# 0.82: how well off and how dear their food as pictures (a coin, a loaf), good green, bad red;
		# their ways the row's second line
		if k.has("b") and int(k.get("n", 1)) > 0:
			var labels: Array = Prosperity.LABELS
			var bi := clampi(int(k.b), 0, labels.size() - 1)
			chips.append({"icon": UI.icon(defs, "coin") if defs.has("items", "coin") else null, "text": String(labels[bi]),
					"tone": "good" if bi >= labels.size() - 2 else ("bad" if bi == 0 else "")})
		if String(s.line).contains("food dear"):
			chips.append({"id": "food", "text": "dear", "tone": "bad"})
		elif String(s.line).contains("food cheap"):
			chips.append({"id": "food", "text": "cheap", "tone": "good"})
		var ways := String(s.line).get_slice(" · ", 0) if bool(s.known) and Known.ways_words(defs, String(k.get("w", ""))) != "" else ("Nothing heard" if not bool(s.known) else "")
		if String(s.trouble) != "":
			ways = (ways + " · " if ways != "" else "") + String(s.trouble)
		sheet.compact({"icon": Pictures.stat("people"), "words": String(s.name), "chips": chips, "sub": sub, "note": ways,
				"note_colour": Palette.WHY if String(s.trouble) != "" else Palette.NOTE, "act": func(): _open_village_known(place)})


## 0.78 (sim/systems/culture.gd): every village's draw and border, home first: its draw as a number
## and a bar with the top three reasons, a trend arrow, the border's reach in tiles and its status
## (drawn toward X, rebelling, a quarter of X, broke away). Home's row adds what would raise it.
func _realm_borders(home: String) -> void:
	var ids := []
	for pl in world.map.places:
		var pid := String(pl.id)
		if Culture.people(world, pid).is_empty() and Culture.quarter_of(world, pid) == "":
			continue
		ids.append(pid)
	if ids.is_empty():
		return
	ids.sort_custom(func(x, y): return (x == home and y != home) or ((x == home) == (y == home) and Culture.draw(world, x) > Culture.draw(world, y)))
	sheet.heading("Borders and draw")
	for pid in ids:
		var d := Culture.draw(world, pid)
		var r := Culture.reach(world, pid)
		var why: Array = Culture.reasons(world, pid)
		var st := Culture.status(world, pid)
		var bits := PackedStringArray()
		bits.append(("Border %d tiles out" % r) if r > 0 else "No border beyond its own")
		if not why.is_empty():
			bits.append(", ".join(why.map(func(x): return String(x[0]))))
		var sub := " · ".join(bits)
		if st != "":
			sub += "
" + st + "."
		var body := "Draw %d of %d: %s.
%s" % [d, int(Culture.DRAW_MOST),
				(", ".join(why.map(func(x): return "%s %d" % [String(x[0]), int(x[1])]))) if not why.is_empty() else "nothing yet",
				("The border reaches %d tiles past its buildings, and grows toward %d." % [r, Culture.target_reach(d)]) if Culture.quarter_of(world, pid) == "" else "A quarter has no border of its own."]
		if st != "":
			body += "
" + st + "."
		if pid == home:
			var raise: String = Culture.raise_words(world, pid)
			sub += "
To raise it: " + raise
			body += "
To raise it: " + raise
		var colour := Palette.HEARTH if pid == home else Palette.TEXT
		var tone := Palette.DANGER if st.begins_with("Rebelling") or st.begins_with("Drawn") else (Palette.GOOD if pid == home else Palette.COLD)
		# 0.82 (the designer: "all that text man. Use more icons and colour"): under the bar, the border's
		# reach and each reason as a picture and its points; a trouble in red; the words in the card
		var chips := [{"id": "range", "text": str(r) if r > 0 else "0", "tone": ""}]
		for x in why:
			chips.append({"icon": _reason_picture(String(x[0])), "text": str(int(x[1])), "tone": ""})
		if st != "":
			chips.append({"text": st, "tone": "bad" if st.begins_with("Rebelling") or st.begins_with("Drawn") else ""})
		sheet.next_chips = chips
		sheet.stat(Places.label(world, pid), str(d), float(d) / Culture.DRAW_MOST, sub, body, tone, colour, Culture.trend(world, pid))


## 0.82: the picture for one of a village's reasons for its draw (Culture.FACTOR_WORDS).
func _reason_picture(word: String) -> Texture2D:
	match word:
		"people":
			return Pictures.stat("people")
		"kinds of building":
			return Pictures.of(defs, "structure:hut")
		"wealth":
			return UI.icon(defs, "coin") if defs.has("items", "coin") else Pictures.stat("esteem")
		"food laid by":
			return Pictures.stat("food")
		"fields and plantings":
			return UI.icon(defs, "barley") if defs.has("items", "barley") else Pictures.stat("tool")
	return Pictures.stat("esteem")


## 0.77 (sim/systems/bands.gd): the bands camped on the map, a row each: its name, how many, its
## leader's renown, where its camp is from home and its dealings with home. A tap for its sheet.
func _realm_bands(home: String) -> void:
	var list: Array = Bands.bands(world, defs).filter(func(g): return g.alive and g.pos != null and not Groups.members(world, g).is_empty())
	if list.is_empty():
		return
	var pc := world.pc_entity()
	sheet.heading("Bands")
	for g in list:
		var people := Groups.members(world, g)
		var chips := [{"id": "people", "text": str(people.size())}]
		var r := Bands.renown(world, g)
		if r > 0:
			chips.append({"id": "melee", "text": str(r)})
		var sub := _cap(NewsText.bearing(world, pc, g.pos)) + "."
		var hw: String = Bands.history_words(g, home, true) if home != "" else ""
		if hw != "":
			sub += " Has " + hw + "."
		elif g.ai.has("story") and String(g.ai.get("story_place", "")) == home:
			sub += " Camped against home."
		var gid: int = g.id
		var foe: bool = hw != "" or (g.ai.has("story") and String(g.ai.get("story_place", "")) == home)
		sheet.compact({"icon": Pictures.stat("band"), "words": _cap(String(g.name)), "chips": chips, "sub": sub,
				"note": _cap(NewsText.bearing(world, pc, g.pos)) + ((" · " + (("has " + hw) if hw != "" else "camped against home")) if foe else ""),
				"note_colour": Palette.WHY if foe else Palette.NOTE, "act": func(): _open_roving(gid)})


## One band: who leads it and how known they are, how many and how armed, where it camps, where it
## came from, and what it has done to home and to each village.
func _open_roving(gid: int) -> void:
	var g = Bands.band_by_id(world, gid)
	if g == null:
		_open_realm()
		return
	var pc := world.pc_entity()
	var home := Places.home_id(world, pc)
	sheet.open(_cap(String(g.name)))
	var people := Groups.members(world, g)
	var lead = Groups.leader(world, g)
	var r := Bands.renown(world, g)
	sheet.chips([{"text": "%d people" % people.size(), "title": "People", "body": "How many camp with them. Past %d they split." % Bands.cap(defs)},
			{"text": "%d armed" % Bands.armed(defs, people), "title": "Armed", "body": "How many carry a weapon. They wear and wield what they take."},
			{"text": "Renown %d" % r, "title": "Renown", "body": "Their leader's name: up with every raid won and every payment, down with every fight lost. A known name makes heads likelier to pay."}])
	var lines := PackedStringArray()
	if lead != null:
		lines.append("Led by %s, whose name is %s." % [lead.name, Bands.renown_word(r)])
	lines.append("They %s." % Bands.origin_words(world, g))
	if g.pos != null:
		lines.append("Their camp is %s, %s." % [NewsText.bearing(world, pc, g.pos), NewsText.walk(world, defs, pc, g.pos)])
	if int(g.ai.get("lean", 0)) > 0:
		lines.append("They are going hungry.")
	var w := int(g.ai.get("rb", {}).get("w", 0))
	if w > 0:
		lines.append("Their last fight went their way.")
	elif w < 0:
		lines.append("They were beaten in their last fight.")
	sheet.note("\n".join(lines), Palette.TEXT)
	var y: Array = g.ai.get("rb", {}).get("y", [0, 0])
	if int(y[0]) + int(y[1]) > 0:
		var parts := []
		if int(y[0]) > 0:
			parts.append("paid them %s" % Bands._times(int(y[0])))
		if int(y[1]) > 0:
			parts.append("refused them %s" % Bands._times(int(y[1])))
		sheet.note("You have %s." % Words.and_list(parts), Palette.HEARTH)
	sheet.heading("Their dealings")
	var any := false
	var places: Array = (g.ai.get("rb", {}).get("h", {}) as Dictionary).keys()
	places.sort_custom(func(a, b): return (0 if a == home else 1) < (0 if b == home else 1) if (a == home) != (b == home) else String(a) < String(b))
	for pl in places:
		var hw: String = Bands.history_words(g, String(pl))
		if hw == "":
			continue
		any = true
		sheet.note("%s: %s." % [Places.label(world, String(pl)), hw.left(1).to_upper() + hw.substr(1)], Palette.DANGER if String(pl) == home else Palette.TEXT)
	if not any:
		sheet.note("Nothing heard of yet.", Palette.MUTED)
	sheet.nav("Back", "", true, func(): _open_realm())
	sheet.fit()


## One village, all the household knows of it, each piece with how long ago it was heard.
func _open_village_known(pid: String) -> void:
	var s: Dictionary = Known.summary(world, defs, pid)
	sheet.open(String(s.name))
	if bool(s.known):
		sheet.note(String(s.last) + ".", Palette.MUTED)
	for f in s.facts:
		sheet.note("%s: %s" % [f[0], f[1]], Palette.TEXT if not String(f[1]).begins_with("Not heard") else Palette.MUTED)
	var home := Places.home_id(world, world.pc_entity())
	var p := Pacts.between(world, home, pid) if home != "" else {}
	if not p.is_empty():
		sheet.note(_pact_words(p, home) + ".", Palette.TEXT)
	_reeve_row(pid, func(): _open_village_known(pid))
	sheet.nav("Back", "", true, func(): _open_realm())
	sheet.fit()


## 0.85 (playtest: "'a reeve from Hearthfold' I never got an option to send a reeve, give village
## leaders that option"): heading your village, send a reeve to another's head for its dues
## (Pacts.send_reeve), from the village's own sheet (Realm) and from Pacts in their head's Talk.
## Shown only to a head; greyed with why when it can't go now.
func _reeve_row(pid: String, back: Callable) -> void:
	var pc := world.pc_entity()
	var home := Places.home_id(world, pc)
	if home == "" or pid == home or not Pacts.player_heads(world, defs, home) or Pacts.head_of(world, defs, pid) == null:
		return
	var why: String = Pacts.reeve_refusal(world, defs, pc, pid)
	var want: int = Pacts.dues_of(world, defs, pid)
	sheet.compact({"icon": UI.icon(defs, "coin") if defs.has("items", "coin") else Pictures.stat("tool"), "words": "Send a reeve for dues",
			"chips": [{"text": "≈%d" % want, "title": "Dues", "body": "Goods worth about this, out of their stores into yours."}], "enabled": why == "",
			"sub": why if why != "" else "Their head pays if they fear you, and thinks less of you; or refuses, and holds it against you.",
			"act": func():
				if _command({"type": "pact", "do": "reeve", "to": pid}):
					var ev: Dictionary = {}
					for i in range(world.events.size() - 1, maxi(-1, world.events.size() - 12), -1):   # (the answer, before the grudge's own events)
						if String(world.events[i].kind) in ["reeve_paid", "reeve_refused"]:
							ev = world.events[i]
							break
					if not ev.is_empty():
						hud.toast(EventText.sentence(ev, world, defs), Palette.GOOD if ev.kind == "reeve_paid" else Palette.TEXT, 6.0)
				back.call()})


func _realm_row(p: Dictionary, place: String) -> void:
	var pid := int(p.id)
	var thr: Array = Pacts.threats(world, String(p.b))
	var sub := "%s%s" % ["Coerced. " if bool(p.get("coerced", false)) else "", ("Near them: %s." % ", ".join(thr)) if not thr.is_empty() else ""]
	sheet.compact({"icon": _pact_icon(String(p.kind)), "words": _pact_words(p, place) if place == Places.home_id(world, world.pc_entity()) else "%s · %s" % [Places.label(world, place), _pact_words(p, place).left(1).to_lower() + _pact_words(p, place).substr(1)],
			"chips": _pact_chips(p), "sub": sub.strip_edges(), "act": func(): _open_pact(pid),
			# 0.82 (the designer: "'Protects Willowham · Coerced' in the button"): coerced, and the trouble near them, inside
			"note": " · ".join((["Coerced"] if bool(p.get("coerced", false)) else []) + (["Near: " + ", ".join(thr)] if not thr.is_empty() else [])),
			"note_colour": Palette.WHY if not thr.is_empty() else Palette.NOTE})


## One pact: what it is, and (heading one side) End it, or Withhold the tithe, each a second tap.
func _open_pact(pid: int) -> void:
	var p := Pacts.by_id(world, pid)
	if p.is_empty():
		_open_realm()
		return
	var home := Places.home_id(world, world.pc_entity())
	var side := home if home == String(p.a) or home == String(p.b) else String(p.a)
	sheet.open(_pact_words(p, side))
	sheet.chips(_pact_pills(p))
	var lines := PackedStringArray()
	if String(p.kind) == "protection":
		lines.append("%s pays %s %d%% of its stores a week; %s owes it defence." % [Places.label(world, String(p.b)), Places.mid(world, String(p.a)), int(p.tithe), Places.mid(world, String(p.a))])
		lines.append("Paid %d times. Next in %s." % [int(p.get("paid", 0)), _days_words(ceilf(float(int(p.next_due) - world.time) / float(Clock.DAY)))])
	else:
		lines.append("Each stands by the other when attacked.")
	if bool(p.get("coerced", false)):
		lines.append("Made by threat: resented.")
	if int(p.get("broken", 0)) > 0:
		lines.append("Word broken %d time%s: twice ends it." % [int(p.broken), "" if int(p.broken) == 1 else "s"])
	sheet.note("\n".join(lines), Palette.TEXT)
	for pl in [String(p.a), String(p.b)]:
		var thr: Array = Pacts.threats(world, pl)
		if not thr.is_empty():
			sheet.note("%s: %s." % [Places.label(world, pl), ", ".join(thr)], Palette.DANGER)
	if (home == String(p.a) or home == String(p.b)) and Pacts.player_heads(world, defs, home):
		var oth := Pacts.other(p, home)
		var threat := Pacts.under_threat(world, oth)
		var revolt: bool = String(p.kind) == "protection" and home == String(p.b) and bool(p.get("coerced", false))
		sheet.compact({"icon": Pictures.stat("intent_flee"), "words": "End it", "chips": [], "sub": "Throw it off." if revolt else ("They're in danger: they'll hold it against you." if threat else "They'll think a little less of you."),
				"act": func(): _confirm("End the pact?", ("%s will hold it against you, and may come for it." % Places.label(world, oth)) if revolt
						else (("%s has trouble at the door: they'll think much less of you, and hold it against you." if threat else "%s will think a little less of you.") % Places.label(world, oth)),
						"End it", func():
							if _command({"type": "pact", "do": "end", "pact": pid}):
								hud.toast("The pact with %s is over." % Places.mid(world, oth), Palette.TEXT, 5.0)
							_open_realm())})
		if String(p.kind) == "protection" and home == String(p.b):
			sheet.compact({"icon": UI.icon(defs, "coin") if defs.has("items", "coin") else null, "words": "Withhold the tithe", "chips": [], "sub": "A broken word: it ends the pact, with a grudge.",
					"act": func(): _confirm("Withhold the tithe?", "A broken word: the pact ends, and %s holds it against you." % Places.mid(world, oth), "Withhold it", func():
						_command({"type": "pact", "do": "withhold", "pact": pid})
						_open_realm())})
	sheet.nav("Back", "", true, func(): _open_realm())
	sheet.fit()


## Talk: someone who heads another village: one row, "Pacts", to its own sheet (offer, ask, ally,
## demand, end), shown when you head yours or there is a pact between the two.
func _pact_row(who, near: bool) -> void:
	var pc := world.pc_entity()
	if who == pc or not who.alive or who.kind != "person":
		return
	var theirs := Places.home_id(world, who)
	var home := Places.home_id(world, pc)
	if theirs == "" or Places.is_group_home(theirs) or theirs == home or Pacts.head_of(world, defs, theirs) != who:
		return
	var p := Pacts.between(world, home, theirs) if home != "" else {}
	if not Pacts.player_heads(world, defs, home) and p.is_empty():
		return
	var who_id: int = who.id
	sheet.compact({"icon": _pact_icon(String(p.kind)) if not p.is_empty() else Pictures.stat("block"), "words": "Pacts with %s" % Places.mid(world, theirs),
			"chips": _pact_chips(p) if not p.is_empty() else [], "enabled": near, "sub": ("Walk over first." if not near else (_pact_words(p, home) + "." if not p.is_empty() else "Protection, an alliance, a tithe.")),
			"act": func(): _open_pact_talk(who_id)})


func _open_pact_talk(who_id: int) -> void:
	var who = world.entities.get(who_id)
	if who == null or not who.alive:
		return
	var pc := world.pc_entity()
	var theirs := Places.home_id(world, who)
	var home := Places.home_id(world, pc)
	sheet.open("Pacts · %s" % Places.label(world, theirs))
	var p := Pacts.between(world, home, theirs)
	var chips := [{"text": "Yours %d" % roundi(Pacts.strength(world, defs, home)), "title": "Your strength", "body": "What %s could put up against a band." % Places.mid(world, home)},
			{"text": "Theirs %d" % roundi(Pacts.strength(world, defs, theirs)), "title": "Their strength", "body": "What %s could put up against a band." % Places.mid(world, theirs)},
			{"text": "Regard %d" % roundi(Social.opinion(world, who.id, pc.id)), "title": "Regard", "body": "What %s thinks of you." % who.name}]
	sheet.chips(chips)
	if not p.is_empty():
		sheet.compact({"icon": _pact_icon(String(p.kind)), "words": _pact_words(p, home), "chips": _pact_chips(p), "act": func(): _open_pact(int(p.id))})
	var thr: Array = Pacts.threats(world, theirs)
	if not thr.is_empty():
		sheet.note("%s: %s." % [Places.label(world, theirs), ", ".join(thr)], Palette.DANGER)
	for what in ["offer", "ask", "ally", "demand"]:
		var why: String = Pacts.ask_refusal(world, defs, pc, what, theirs, 10)
		var label: String = {"offer": "Offer protection", "ask": "Ask their protection", "ally": "Offer an alliance", "demand": "Demand a tithe"}[what]
		var sub: String = {"offer": "You defend them; they pay a tithe.", "ask": "They defend you; you pay a tithe.", "ally": "Each stands by the other. No tithe.",
				"demand": "By threat. Word of it goes round, and they'll hold it against you."}[what]
		var w2: String = what
		sheet.compact({"icon": _pact_icon(what), "words": label, "chips": [], "enabled": why == "", "sub": why if why != "" else sub,
				"act": func(): _open_pact_ask(who_id, w2)})
	_reeve_row(theirs, func(): _open_pact_talk(who_id))
	sheet.nav("Back", "", true, func(): _open_talk(world.entities[who_id]))
	sheet.fit()


## The second tap: what it would mean, the tithe picked (5-25), then "Not now" or the ask.
func _open_pact_ask(who_id: int, what: String) -> void:
	var who = world.entities.get(who_id)
	if who == null:
		return
	var theirs := Places.home_id(world, who)
	var tithed := what != "ally"
	var title: String = {"offer": "Offer protection?", "ask": "Ask their protection?", "ally": "Offer an alliance?", "demand": "Demand a tithe?"}[what]
	sheet.open(title)
	var nm := _mid_place(theirs)
	if what in ["ask", "demand"]:
		nm = _cap(nm)
	var words: String = {"offer": "You defend %s when it's attacked; it pays %d%% of its stores each week. A light tithe builds goodwill, a heavy one resentment.",
			"ask": "%s defends you when you're attacked; you pay %d%% of the stores each week.",
			"ally": "You and %s stand by each other when either is attacked.",
			"demand": "%s pays %d%% of its stores each week, or else. Its head weighs your strength against theirs. Yielded to or not, word of it goes round and they hold it against you; a cowed village throws it off when you look weak."}[what]
	sheet.note(words % ([nm, _pact_tithe] if tithed else [nm]), Palette.TEXT)
	if tithed:
		sheet.counter("Tithe %d%%" % _pact_tithe, _pact_tithe > Pacts.TITHE_LEAST, _pact_tithe < Pacts.TITHE_MOST,
				func():
					_pact_tithe = maxi(Pacts.TITHE_LEAST, _pact_tithe - 5)
					_open_pact_ask(who_id, what),
				func():
					_pact_tithe = mini(Pacts.TITHE_MOST, _pact_tithe + 5)
					_open_pact_ask(who_id, what))
	sheet.action("Not now", "Nothing changes.", true, func(): _open_pact_talk(who_id))
	var yes: String = {"offer": "Offer it", "ask": "Ask it", "ally": "Offer it", "demand": "Demand it"}[what]
	sheet.action(yes, "", true, func():
		var t := _pact_tithe if tithed else 0
		if _command({"type": "pact", "do": what, "to": theirs, "tithe": t}):
			var ev := _last_event("pact_answered")
			var yes_ := int(ev.get("data", {}).get("yes", 0)) == 1
			hud.toast("%s: %s · %s" % [who.name, "yes" if yes_ else "no", String(ev.get("data", {}).get("why", ""))], Palette.GOOD if yes_ else Palette.TEXT, 6.0)
		_open_pact_talk(who_id))
	sheet.fit()


## The verbs a line about someone puts after their name, as they read after "You" (`_you`).
const YOU_VERBS := {"minds": "mind", "hands": "hand"}


## A line about the player said to them: "Wren's band" -> "Your band" first, "your band" after; "Wren set" -> "You set"; "for Wren" -> "for you".
static func _you(t: String, nm: String) -> String:
	if t.begins_with(nm + "'s "):
		t = "Your " + t.substr(nm.length() + 3)
	elif t.begins_with(nm + " "):
		t = "You " + t.substr(nm.length() + 1)
		var verb := t.get_slice(" ", 1)
		if YOU_VERBS.has(verb):   # "You minds Ashby" -> "You mind Ashby"
			t = "You " + String(YOU_VERBS[verb]) + t.substr(4 + verb.length())
	return t.replace(" " + nm + "'s ", " your ").replace(" " + nm, " you")


func _last_event(kind: String) -> Dictionary:
	for i in range(world.events.size() - 1, -1, -1):
		if world.events[i].kind == kind:
			return world.events[i]
	return {}


static func _and_list(names: Array) -> String:
	if names.size() <= 1:
		return "".join(names)
	return Words.and_list(names)


# --- skills (0.12, playtest: "what level my skills are, what I can do with them, what I might do") ---

## 0.29 (playtest: "how do I see my stats?"): the three attributes and what each does, the
## guard, what can be carried, what is worn and in hand, and whatever is changing the needs.
func _open_character() -> void:
	var pc := world.pc_entity()
	sheet.open("%s" % pc.name)
	_skills_tabs("you")
	var years: int = int((world.time - int(pc.born)) / Clock.year_seconds(defs.config.calendar))
	# 0.82 (the designer: "Character sheet: sections, first 'Who I am', then needs and mood, body and
	# health, skills summary, faith, household and work share, gear"): seven sections, a heading each.
	# --- Who I am: age, people, nature, what's said of you (0.39: chips, each tapped for more) ---
	sheet.heading("Who I am")
	_portrait(pc)   # 0.96: a large picture, as the map draws you, in what you have on
	var you := [{"text": "%d years" % years, "title": "Age", "body": "%d years old." % years}]
	if String(pc.people) != "":   # the peoples (format 14)
		var traits := Peoples.words(defs, String(pc.people))
		var folk := _folk_line(pc)   # 0.94: "Elf · Norse": your people and your name's culture
		var tongue := Tongues.label(defs, Tongues.of_person(defs, pc)) if not Tongues.ids(defs).is_empty() else ""
		you.append({"text": folk if folk != "" else (_cap(Peoples.one(defs, pc).get_slice(" ", 1)) if Peoples.one(defs, pc).contains(" ") else _cap(Peoples.one(defs, pc))), "title": "People",
				"body": "You are %s.%s%s" % [Peoples.one(defs, pc), (" Your name is of the %s naming culture." % tongue) if tongue != "" else "", ("\n\n" + "\n".join(traits)) if not traits.is_empty() else " Nothing about that sets you apart from most folk here."]})
	sheet.chips(you)
	_worships_row(pc)   # 0.91: "Worships: <icon> <God>"
	var pc_id: int = pc.id
	sheet.nav("Your family", "Parents, grandparents, brothers and sisters, partners, children.", true, func(): _open_family(pc_id))   # 0.91 (the designer: "no way to view your own family")
	_nature_rows(pc)   # 0.54.2: your nature, earned from what you do
	var said_of: Array = ReputeText.known_lines(world, defs, pc)   # 0.59: what people say of you, in words
	if not said_of.is_empty():
		sheet.note("What people say of you", Palette.TEXT)
		for r in said_of:
			sheet.note(String(r[0]), Palette.GOOD if bool(r[1]) else Palette.DANGER)
	# --- Needs and mood: mood and pace, the standing needs (and your aim), what lastingly changes them ---
	sheet.heading("Needs and mood")
	var mood_now := Needs.mood(defs, pc)
	sheet.chips([{"text": "Mood %d · %s" % [roundi(mood_now), _mood_word(mood_now).to_lower()], "colour": Palette.TEXT if mood_now >= 35.0 else Palette.HEARTH,
				"title": "Mood", "body": "Mood %d of 100. Below %d a bad spell becomes possible. Tap the mood on the top bar for what's weighing on it." % [roundi(mood_now), int(defs.config.person.break_below_mood)]},
			{"text": "Pace %d%%" % roundi(Needs.capacity(defs, pc) * 100.0), "colour": Palette.TEXT if Needs.capacity(defs, pc) >= 0.99 else Palette.HEARTH,
				"title": "Pace", "body": "Working and walking at %d%% of your best: needs in a bad way, injuries, and sickness slow you." % roundi(Needs.capacity(defs, pc) * 100.0)}])
	_standing_notes(pc)   # 0.31+: safety, esteem, comfort, purpose
	if not pc.modifiers.is_empty():
		# 0.39: one icon per change under its need ("FOOD FALLS FASTER": hearthglow +15%, knit
		# +20%), each tapped for the sentence these used to be, a line apiece.
		var by_need := {}
		var order := []
		for m in pc.modifiers:
			var nd: Dictionary = defs.get_def("needs", String(m.need)) if defs.has("needs", String(m.need)) else {}
			var mult := float(m.get("rate_mult", 1.0))
			var src := String(m.get("source", ""))
			var spell := src.trim_prefix("spell:") if src.begins_with("spell:") and defs.has("spells", src.trim_prefix("spell:")) else ""
			var from := "hardened to it" if src == "hardening" else ("the price of %s" % defs.get_def("spells", spell).label.to_lower() if spell != "" else _source_words(src))
			var pct := absi(roundi((mult - 1.0) * 100.0))
			var words := "%s falls %d%% %s" % [String(nd.get("label", m.need)), pct, "faster" if mult > 1.0 else "slower"]
			var key := String(m.need) + ("+" if mult > 1.0 else "-")
			if not by_need.has(key):
				by_need[key] = {"word": "%s falls %s" % [String(nd.get("label", m.need)), "faster" if mult > 1.0 else "slower"], "things": []}
				order.append(by_need[key])
			by_need[key].things.append({"tex": Pictures.of(defs, "spell:" + spell) if spell != "" else Pictures.stat(String(m.need) if String(m.need) != "warmth" else "need_warmth"),   # 0.65: the spells' and needs' own pictures
					"bg": Palette.PANEL_HI, "tone": Palette.DANGER if mult > 1.0 else Palette.GOOD, "abbr": "hardy" if src == "hardening" else String(Array(_source_words(src).split(" "))[-1]).left(5), "badge": "%s%d%%" % ["+" if mult > 1.0 else "−", pct],
					"title": _cap(defs.get_def("spells", spell).label) if spell != "" else _cap(from), "body": "%s: %s." % [words, from]})
		sheet.icon_groups(order)
	# --- Body and health: HP, armour, injuries, the three attributes ---
	sheet.heading("Body and health")
	# 0.65 (phase 2): HP as the fight strip draws it, a heart and the number at the bar's end; armour and warmth worn as chips
	sheet.bar_row(Pictures.stat("hp"), "HP", float(pc.hp), float(maxi(1, pc.hp_max)), Palette.GOOD if pc.hp >= pc.hp_max else Palette.DANGER,
			"HP %d of %d: lost first in a fight, back quickly with rest. Once it's gone, the blows fall on Strength, and at 0 Strength, death." % [pc.hp, pc.hp_max])
	sheet.chip_line([{"id": "armour", "text": str(Combat.armour_of(defs, pc)), "tone": ""}, {"id": "warmth", "text": str(int(Needs.carried_property(defs, pc, "insulation"))), "tone": ""},
			{"id": "damage", "text": String(Arms.hand(defs, pc, "melee").get("weapon", {}).get("damage", "d4")), "tone": ""}])
	if not pc.injuries.is_empty() or not pc.conditions.is_empty():
		sheet.nav("Injuries and sickness", "%d to see to" % (pc.injuries.size() + pc.conditions.size()), true, _open_health)
	var what := {
		"strength": "What you can carry (%d now), and what takes the blows once your guard is gone: at 0, death." % roundi(Inventory.carry_limit(defs, pc)),
		"dexterity": "Getting clear of a fight: the higher it is, the likelier each step away from someone beside you.",
		"willpower": "Holding your nerve: the higher it is, the likelier you stand when a fight turns.",
	}
	var Body = load("res://sim/systems/body.gd")
	for a in ["strength", "dexterity", "willpower"]:
		var base := int(pc.attributes.get(a, 10))
		var now: int = Combat.attr(defs, pc, a)
		var leans := PackedStringArray()
		for sk in defs.listed("skills"):
			if Body.attribute_of(defs, sk) == a:
				leans.append(String(defs.get_def("skills", sk).label).to_lower())
		var pace: float = Body.SPEED_PER_POINT * (now - 10) * 100.0
		var b: Dictionary = pc.ai.get("body", {})
		var toward: int = int(b.get("days", {}).get(a, 0))
		# 0.39: one row an attribute: the number, a bar of the days of hard use toward the next
		# point, the skills it paces in a few words; the explanation behind a tap.
		var body := "%s%s%s%s" % [what[a], (" Work at %s goes %s%d%%." % [", ".join(leans), "+" if pace >= 0.0 else "", roundi(pace)]) if not leans.is_empty() and now != 10 else (" It sets the pace of %s." % ", ".join(leans) if not leans.is_empty() else ""),
				(" %d without your injuries." % base) if now != base else "",
				("\n\n%d of %d days of hard use towards the next point." % [toward, Body.GROW_DAYS]) if base < Body.CAP else "\n\nAs high as use can take it."]
		var sub := " · ".join(leans) + ((" · %s%d%% pace" % ["+" if pace >= 0.0 else "", roundi(pace)]) if now != 10 and not leans.is_empty() else "")
		sheet.stat(a.capitalize(), str(now) if now == base else "%d*" % now, float(toward) / float(Body.GROW_DAYS) if base < Body.CAP else -1.0, sub, body, Palette.PROGRESS,   # 0.82: a bar toward something is blue
				Palette.TEXT if now >= base else Palette.DANGER)
	sheet.more("How attributes grow", "Attributes", "Attributes grow with use: weeks of hard work that leans on one raise it a point, up to %d. A point above 10 wanes when it goes unused, and with age Strength and Dexterity fall. Hard days, hungry or cold, build Willpower, and Willpower keeps a bad spell at bay.\n\nThe bar under each is the days of hard use toward its next point." % Body.CAP)
	# --- Skills: the best few, a picture and a level each (the Skills tab has the rest) ---
	_skill_summary(pc)
	# --- Faith (0.81) ---
	_faith_rows(pc)   # 0.81: your god, or none
	# --- Household and work: a partner apart, the household's view of your share ---
	# --- 0.39 seam: more lines for the Character sheet go here, above the gear. ---
	_char_head = "Household and work"
	_partner_rows(pc)   # 0.56: a partner who lives apart: where, how long since, and letting go (0.85: every partner)
	_share_row(pc)   # 0.50: what the household thinks of the work you do
	_char_head = ""
	# --- Gear: worn and in hand, the workings on it, the load ---
	sheet.heading("Gear")
	sheet.icon_groups(_gear_groups(pc, true, true))   # 0.39: icons to tap, not a sentence
	_magic_row(pc)   # 0.69.1: the workings on you and your gear
	if _too_thin(pc) != "":
		sheet.note(_too_thin(pc), Palette.HEARTH)
	var load_kg := Inventory.weight(defs, pc.inventory)
	var limit_kg := Inventory.carry_limit(defs, pc)
	sheet.stat("Carrying", "%d/%d" % [roundi(load_kg), roundi(limit_kg)], load_kg / maxf(1.0, limit_kg), _pace_words(pc),
			"Carrying %d kg of the %d you can lift (Strength, and a handcart if you have one). %s" % [roundi(load_kg), roundi(limit_kg), _pace_words(pc)],
			Palette.PROGRESS if load_kg < limit_kg * 0.9 else Palette.HEARTH)
	sheet.fit()


## 0.82: a Character sheet section's heading, put down by the first row that has something to show
## under it ("" once put down, or outside the sheet's sections).
var _char_head := ""

func _char_heading() -> void:
	if _char_head != "":
		sheet.heading(_char_head)
		_char_head = ""


## 0.82: the Character sheet's Skills section: the best six skills, each its picture and level, a tap
## for the Skills tab.
func _skill_summary(pc) -> void:
	var have := []
	for sk in defs.listed("skills"):
		var lv := float(pc.skills.get(sk, 0.0))
		if lv >= 1.0:
			have.append([sk, lv])
	if have.is_empty():
		return
	have.sort_custom(func(x, y): return float(x[1]) > float(y[1]))
	sheet.heading("Skills")
	var chips := []
	for x in have.slice(0, 6):
		chips.append({"icon": Pictures.skill(defs, String(x[0])), "text": "%s %d" % [String(defs.get_def("skills", String(x[0])).label), floori(float(x[1]))], "tone": ""})
	sheet.chip_line(chips)
	if have.size() > 6:
		sheet.nav("All skills", "%d more" % (have.size() - 6), true, _open_skills)


## 0.56 (sim/systems/settling.gd; playtest: "decide how to handle me having a partner that might
## never come back"): a partner who lives apart, where they are and how long since you were
## together, when it fades, and "Let them go" (no blame either way).
## 0.85 (more than one partner: the player is free): every partner has a row, those at home with
## you too ("living with you"), so two or three are all on the sheet.
func _partner_rows(pc) -> void:
	var rows := []
	for b in Social.bonds_of(world, pc.id, "partner"):
		var o = world.entities.get(Social.other(b, pc.id))
		if o == null or (not o.alive and not Settling.abroad(o)):
			continue
		rows.append([b, o])
	if rows.is_empty():
		return
	_char_heading()
	sheet.note("Your partners" if rows.size() > 1 else "Your partner", Palette.TEXT)
	var cool := int(Settling._f(defs, "cool_days"))
	var lapse := int(Settling._f(defs, "lapse_days"))
	for r in rows:
		var b: Dictionary = r[0]
		var o = r[1]
		if Settling.together(world, b):   # 0.85: at home with you: a plain row, nothing to fade
			var at := Places.home_id(world, o)
			sheet.stat(o.name, "home", -1.0, "living with you", "%s lives with you%s." % [o.name, (" at %s" % EventText._place(world, at)) if at != "" else ""], Palette.GOOD, Palette.TEXT)
			continue
		var days := Settling.days_apart(world, b)
		var where := ""
		if Settling.abroad(o):
			var p = load("res://sim/systems/far.gd").place_by_id(world, int(o.ai.left.get("far", -1)))
			where = "gone home to %s, %d days' road beyond the %s gate" % [String(o.ai.left.get("home", "far away")), int(p.days) if p != null else 0, String(p.gate) if p != null else ""]
		elif o.ai.has("trader"):
			where = "on the road, trading"
		else:
			var h := Places.home_id(world, o)
			where = "living at %s" % EventText._place(world, h) if h != "" else "with no home of their own"
		var since := "together today" if days == 0 else ("last together %d day%s ago" % [days, "" if days == 1 else "s"])
		var when := ("Apart %d days, it fades: %d to go." % [lapse, lapse - days]) if days < lapse else ""
		var body := "%s, %s. %s%s" % [o.name, where, _cap(since), (" " + when) if when != "" else ""]
		if Settling.abroad(o):
			body += " %s may come back on %s's next trading round; they come oftener while %s lives there." % [o.name, String(o.ai.left.get("home", "")), o.name]
		elif days >= cool:
			body += " It's cooling between you."
		sheet.stat(o.name, "%d/%d" % [days, lapse], clampf(float(days) / float(lapse), 0.0, 1.0), "%s · %s" % [where, since], body,
				Palette.HEARTH if days >= cool else Palette.GOOD, Palette.TEXT)
		var oid: int = o.id
		var oname: String = o.name
		sheet.sure_action("Let %s go" % oname, "End it without blame: no hard feelings either way, and you're free to find someone else.", true, func():   # 0.69.1: a second tap ends it
			if _command({"type": "end_partner", "of": oid}):
				hud.toast("You and %s are no longer partners: no hard feelings." % oname, Palette.TEXT, 6.0)
				_open_character())


## 0.54.2 (sim/systems/nature.gd; playtest: "Traits come from what you actually do... Shown on the
## Character sheet as they form"): the traits you hold as chips, each tapped for what it means and
## what earned it; then the ones forming ("Leaning bold", "A little caring") with how near, and a
## note that it comes from what you do.
func _nature_rows(pc) -> void:
	var c: Dictionary = Nature.cfg(defs)
	if c.is_empty() or not Nature.earned(pc):
		return
	var rows: Array = Nature.standing(defs, pc)
	var held := []
	for r in rows:
		if r.held:
			var td: Dictionary = load("res://sim/systems/traits.gd").def_of(defs, r.id)
			held.append({"text": String(r.label), "colour": Palette.HEARTH, "title": String(r.label),
					"body": "%s\n\nKnown for it: %s." % [PlainNotes.of(String(td.get("notes", ""))), Words.and_list(r.deeds) if not r.deeds.is_empty() else "what you have done"]})
	if not held.is_empty():
		sheet.chips(held)
	for r in rows:
		if r.held:
			continue
		var word := "Leaning %s" % String(r.label).to_lower() if r.forming else "A little %s" % String(r.label).to_lower()
		var sub := " · ".join(r.deeds.slice(0, 2))
		sheet.stat(word, "%d/%d" % [floori(r.pts), int(r.of)], clampf(r.pts / maxf(1.0, r.of), 0.0, 1.0), sub,
				"%s: %d of the %d points that make it yours%s. %s" % [word, floori(r.pts), int(r.of),
					(", and ahead of " + Nature.opposite(defs, r.id) + " by " + str(int(c.margin))) if Nature.opposite(defs, r.id) != "" else "",
					("From " + Words.and_list(r.deeds) + ".") if not r.deeds.is_empty() else ""], Palette.PROGRESS)   # 0.82: a bar filling toward something is blue
	if rows.is_empty():
		sheet.note("Nothing marks you out yet.", Palette.TEXT)
	# (0.84, words: the "Where your nature comes from ›" card was taller than the screen; Help's Nature topic says it)


## 0.96 (the designer: "The character sheet shows a large picture of the character"): the figure as the
## map draws it now (Pictures.dressed over Dress.of: 0.73's gear on them, glows and all), drawn large
## with crisp pixels, and a line of what shows. Made once per look (the cache is the map's own).
const PORTRAIT_PX := 168

func _portrait(pc) -> void:
	var dress: Dictionary = Dress.of(world, defs, pc)
	var tex: Texture2D = Pictures.dressed(world, defs, pc, dress)
	if tex == null:
		return
	var k: int = maxi(1, PORTRAIT_PX / maxi(1, tex.get_height()))
	var box := CenterContainer.new()
	box.mouse_filter = Control.MOUSE_FILTER_PASS
	box.set_meta("portrait", true)
	var tr := TextureRect.new()
	tr.texture = tex
	tr.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	tr.custom_minimum_size = Vector2(tex.get_width() * k, tex.get_height() * k)
	tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tr.set_meta("portrait", true)
	box.add_child(tr)
	sheet.add(box)
	var shown := PackedStringArray()
	for part in dress.parts:
		var it := String(part[1])
		if defs.has("items", it):
			var lab := String(defs.get_def("items", it).label).to_lower()
			if not shown.has(lab):
				shown.append(lab)
	if int(pc.id) != int(world.pc):   # 0.97 (the designer: a villager's sheet shows their picture too)
		sheet.note(("As %s looks now: %s." % [pc.name, Words.and_list(shown)]) if not shown.is_empty() else "As %s looks now: in their own clothes, nothing in hand." % pc.name, Palette.MUTED)
		return
	sheet.note(("As you look now: %s." % Words.and_list(shown)) if not shown.is_empty() else "As you look now: in your own clothes, nothing in hand.", Palette.MUTED)


## 0.81 (sim/systems/gods.gd): your god (or none), its favour, its taboo, and the choice.
func _faith_rows(pc, reopen := Callable()) -> void:
	var c: Dictionary = Gods.cfg(defs)
	if c.is_empty():
		return
	sheet.heading("Faith")
	var g := Gods.of(pc)
	if g == "":
		sheet.note("You follow no god.", Palette.TEXT)   # 0.82: how faith works is Help's (The gods)
	else:
		var gd: Dictionary = Gods.god(defs, g)
		var fv := Gods.favour(pc)
		var most := int(c.favour_most)
		var f = pc.ai.get(Gods.KEY, {})
		var fellows: String = "" if not f.has("n") else (" Nobody else at home follows %s." % Gods.name_of(defs, g) if int(f.n) == 0 else " %d others at home follow %s too." % [int(f.n), Gods.name_of(defs, g)])
		sheet.stat(String(gd.label), "Favour %d" % fv, clampf(float(fv) / float(most), 0.0, 1.0), "God of %s. Taboo: %s." % [String(gd.of), Gods.taboo_words(defs, g)],
				"%s, god of %s. %s\n\nFavour %d of %d. An offering at one of %s shrines (once a day; more at a shrine than at sticks, more again at a temple) and prayer raise it; it fades a little each day. With favour, now and then a prayer is answered: %s.\n\nTaboo: %s. Breaking it costs favour, mood, and the regard of those at home who follow %s.%s" % [
					String(gd.label), String(gd.of), PlainNotes.of(String(gd.get("notes", ""))), fv, most, Gods.name_of(defs, g) + "'s", String(gd.answer_words), Gods.taboo_words(defs, g), Gods.name_of(defs, g), fellows], Palette.GOOD)   # 0.99 (favour_bar_colour; the designer: "the bar is red, which implies bad, but 100 favour is good"): green, as every bar where more is better
		var bl = pc.ai.get(Gods.BLESS)
		if bl is Dictionary and not bl.has("angry"):
			sheet.note("Answered: %s." % String(gd.answer_words), Palette.GOOD)
	var angry = pc.ai.get(Gods.BLESS)
	if angry is Dictionary and angry.has("angry"):   # 0.86: a shrine burned: its god's answer turned against you (Gods.shrine_wronged)
		sheet.note("%s is angry with you: %s turned against you for a few days." % [Gods.name_of(defs, String(angry.get("g", ""))), String(Gods.god(defs, String(angry.get("g", ""))).get("answer_words", "a blessing"))], Palette.DANGER)
	sheet.begin_fold("Follow a god" if g == "" else "Turn to another god", "faith:pick")
	var sting: String = Gods.leave_words(world, defs, pc)   # 0.96: leaving a god stings, said before you choose
	for gid in Gods.ids(defs):
		if gid == g:
			continue
		var od: Dictionary = Gods.god(defs, gid)
		var pick: String = gid
		var follow := func():
			if _command({"type": "set_god", "god": pick}):
				(reopen if reopen.is_valid() else _reopen_character).call()
		var fb := sheet.sure_action("Follow %s" % String(od.label), "%sGod of %s. Taboo: %s." % [(sting + " ") if sting != "" else "", String(od.of), Gods.taboo_words(defs, gid)], true, follow,
				"%s\n\nOfferings: %s.\nAnswered prayers: %s." % [PlainNotes.of(String(od.get("notes", ""))), _god_offerings(gid), String(od.answer_words)])
		_god_card_on(fb, gid)
	if g != "":
		sheet.sure_action("Follow no god", sting, true, func():
			if _command({"type": "set_god", "god": ""}):
				(reopen if reopen.is_valid() else _reopen_character).call())
	sheet.end_fold()


## 0.97 (the designer: "a religion log in the main menu that shows all the religion related stuff"):
## Menu → Faith: your god and favour (the character sheet's faith rows), then every change to favour,
## newest first, from the event log (FaithLog), and the night's fade said as a rule.
const FAITH_LOG_DAYS := 60

func _open_faith() -> void:
	var pc := world.pc_entity()
	sheet.open("Faith")
	sheet.min_frac = 1.0   # 0.98 (the designer: "The faith sheet opens very very small and makes me scroll a lot, just make it full screen")
	_faith_rows(pc, func(): _reopen_fresh(_open_faith))
	if Gods.of(pc) == "":
		return
	sheet.heading("Favour, lately")
	var fv := Gods.favour(pc)
	sheet.note("Favour fades a little each night: about %d tonight." % FaithLog.fade_of(defs, fv) if fv > 0 else "Favour fades a little each night.", Palette.MUTED)
	var list: Array = FaithLog.entries(world, defs, pc, world.time - FAITH_LOG_DAYS * Clock.DAY)
	if list.is_empty():
		sheet.note("Nothing has changed your favour lately: an offering at a shrine or a prayer raises it.", Palette.MUTED)
		return
	list.reverse()
	var today := Clock.day(world.time)
	for en in list:
		var ago: int = today - Clock.day(int(en.t))
		var when := "Today" if ago <= 0 else ("Yesterday" if ago == 1 else "%d days ago" % ago)
		sheet.note("%s · %s: %s" % [when, String(en.text), FaithLog.delta_words(en)], en.colour)
	sheet.fit()   # 0.98: it never fitted, so it kept the last sheet's height (the designer: "opens very very small")


## 0.88 (playtest: after "Follow the Anvil" the god cards' words were gone, but for half of "Follow
## the Quiet"; "reloading the sheet fixed it, maybe force a fresh one after a change of god"): the
## sheet closed and opened afresh a frame later, not redrawn in place under the thumb, and put back
## where it was scrolled to.
func _reopen_character() -> void:
	_reopen_fresh(_open_character)


## 0.88 (playtest: the Do sheet's "Work on workshop" row drawn shunted down, under its own chips; "Row
## shunted down was fine when I reopened, so I guess just do the same thing"): a sheet that redraws
## itself after a tap is closed and opened afresh a frame later, as the god cards are, and put back
## where it was scrolled to.
func _reopen_fresh(open_fn: Callable) -> void:
	var at: int = sheet._scroll.scroll_vertical
	sheet.hide()
	await get_tree().process_frame
	open_fn.call()
	await get_tree().process_frame
	await get_tree().process_frame
	if sheet.visible:
		sheet._scroll.scroll_vertical = at


func _god_offerings(gid: String) -> String:
	var bits := PackedStringArray()
	for it in Gods.god(defs, gid).get("offerings", []):
		bits.append(String(defs.get_def("items", String(it)).get("label", it)).to_lower())
	return ", ".join(bits) + ", or any food"


## 0.81: a shrine beside you: whose, and an offering if it's your god's. Rows that can be done.
func _offer_rows(pc, back: Callable) -> int:
	if pc.pos == null or Gods.cfg(defs).is_empty():
		return 0
	var s = Gods.shrine_near(world, defs, pc.pos)
	if s == null:
		return 0
	var why: String = Gods.offer_refusal(world, defs, pc)
	var g := String(s.god)
	sheet.heading(_cap(Gods.shrine_words(defs, s)))
	var item: String = Gods.pack_offering(defs, pc, Gods.of(pc)) if Gods.of(pc) != "" else ""
	var add := int(Gods.cfg(defs).per_offering[Gods.level(defs, s) - 1])
	var offer := func():
		if _command({"type": "offer"}):
			back.call()
	sheet.action("Offer %s" % (String(defs.get_def("items", item).get("label", "food")).to_lower() if item != "" else "food"),
			why if why != "" else "One from your pack to %s: favour +%d (%d now). Once a day." % [Gods.name_of(defs, g), add, Gods.favour(pc)], why == "", offer,
			"%s takes %s." % [_cap(Gods.name_of(defs, g)), _god_offerings(g)], Pictures.stat("god_" + g))   # 0.83.3: the god's sign on it
	# 0.60: a prayer alone, any day (systems/worship.gd); 0.87: at a shrine of your own god
	var pray_no: String = Worship.pray_refusal(world, defs, pc)
	var ph := float(Worship.cfg(defs).get("pray_hours", 1))
	sheet.action("Pray · %s" % _num(ph) + (" hour" if ph == 1.0 else " hours"), pray_no if pray_no != "" else "An hour's quiet prayer.",
			pray_no == "", func():
				sheet.close()
				_on_sleep({"type": "pray", "hours": ph}))
	return (1 if why == "" else 0) + (1 if pray_no == "" else 0)


## 0.50 (sim/systems/share.gd): one row: whether the household thinks `e` pulls their weight,
## the figure behind it under a tap. Nothing for someone living alone.
func _share_row(e) -> void:
	var st: Dictionary = Share.status(world, defs, e)
	var state := String(st.get("state", ""))
	if state == "" or state == "alone":
		return
	_char_heading()
	var ratio: float = float(st.get("ratio", 1.0))
	var word: String = {"carries": "Carrying the house", "fair": "Pulling weight", "idle": "Idle", "exempt": "Not expected to work"}.get(state, "")
	var colour: Color = {"carries": Palette.GOOD, "fair": Palette.GOOD, "idle": Palette.DANGER, "exempt": Palette.MUTED}.get(state, Palette.TEXT)
	var body := "%s\n\nThe household keeps a rough tally of who does the work: about %.1f hours a day lately from %s. Everyone is expected to do a fair share, the old, the sick, and the hurt less. Fall well below it and housemates think less of you each day; keep it up and one asks you to do your share, and if they think little of you, you lose your place at the table and your bed." % [
			String(st.get("line", "")), float(st.get("hours", 0.0)), "you" if e.id == world.pc else e.name]
	if int(st.get("days", 0)) > 0:
		body += "\n\nIdle for %d days now." % int(st.days)
	sheet.stat("At home", word, clampf(ratio / 1.5, 0.0, 1.0), String(st.get("line", "")), body, colour)


func _goal_words(g: Dictionary) -> String:
	var gd: Dictionary = defs.get_def("goals", String(g.get("id", "")))
	if String(gd.get("kind", "")) == "skill_level" and String(g.get("skill", "")) != "":
		return "master %s (level %d)" % [String(defs.get_def("skills", String(g.skill)).get("label", g.skill)).to_lower(), int(gd.level)]
	return String(gd.get("label", g.get("id", ""))).to_lower()


## 0.31+: which way a need is going, as -2..2: one arrow past TREND_SLOW a game hour, two past
## TREND_FAST. A new character or a reload starts afresh.
## 0.57 (playtest: "The need arrows should be more responsive. I can see my warmth bar going up,
## but the arrows keep pointing down for a while"): the level now against the newest sample at
## least TREND_WINDOW old (10-12 game minutes; samples every TREND_EVERY), not the oldest of
## the last hour, which kept an hour's fall pointing down long after the fire turned it round.
const TREND_EVERY := 120
const TREND_WINDOW := 600
const TREND_SPAN := 900
const TREND_SLOW := 1.5
const TREND_FAST := 8.0
## 0.68.1 (the designer: rest's down arrow flickered): a need that always moves (rest falls all day,
## about TREND_SLOW an hour, so it crossed the line and back) shows its arrow solid, by any change.
## 0.83.3 (the designer: "Food arrow flickers as it goes down, make it solid"): food and water fall all
## day too (food ~0.5 an hour at rest, more at work: about the line), so they are steady as rest is;
## and every arrow holds what it shows until a new reading has stood for TREND_HOLD game seconds
## (`_trend_held`): a reading that comes and goes between samples never shows.
const TREND_STEADY := ["rest", "food", "water"]
const TREND_HOLD := 240
var _trend_hist := {}   # need id -> [[time, level], ...]
var _trend_pc := -1
var _trend_shown := {}   # need id -> [shown, the reading waiting to be shown, since (game s)]

func _trend(id: String, level: float) -> int:
	if world.pc != _trend_pc:
		_trend_pc = world.pc
		_trend_hist = {}
		_trend_shown = {}
	var now_d := _trend_now(id, level)
	var held: Array = _trend_shown.get(id, [])
	var out := _trend_held(held, now_d, world.time)
	_trend_shown[id] = held
	return out


## The arrows to show, given the reading now and `held` ([shown, waiting, since], filled in place): the
## first reading shows at once; after that a different reading shows once it has stood TREND_HOLD.
static func _trend_held(held: Array, reading: int, now: int) -> int:
	if held.is_empty() or now < int(held[2]):   # (a reload or a jump back: start afresh)
		held.assign([reading, reading, now])
		return reading
	if reading == int(held[0]):
		held[1] = reading
		held[2] = now
		return reading
	if reading != int(held[1]):
		held[1] = reading
		held[2] = now
	elif now - int(held[2]) >= TREND_HOLD:
		held[0] = reading
	return int(held[0])


func _trend_now(id: String, level: float) -> int:
	var hist: Array = _trend_hist.get(id, [])
	if hist.is_empty() or world.time - int(hist[-1][0]) >= TREND_EVERY or world.time < int(hist[-1][0]):
		if not hist.is_empty() and world.time < int(hist[-1][0]):
			hist = []
		hist.append([world.time, level])
		while hist.size() > 1 and world.time - int(hist[0][0]) > TREND_SPAN:
			hist.pop_front()
		_trend_hist[id] = hist
	return _trend_of(hist, world.time, level, 0.0 if id in TREND_STEADY else TREND_SLOW)


## The arrows for `level` now from `hist` ([[time, level], ...], oldest first): -2..2.
static func _trend_of(hist: Array, now: int, level: float, slow := TREND_SLOW) -> int:
	if hist.size() < 2:
		return 0
	var base: Array = hist[0]
	for i in range(hist.size() - 1, -1, -1):
		if now - int(hist[i][0]) >= TREND_WINDOW:
			base = hist[i]
			break
	var span: float = float(now - int(base[0])) / 3600.0
	if span <= 0.05:
		return 0
	var rate: float = (level - float(base[1])) / span
	if absf(rate) < slow or rate == 0.0:
		return 0
	return (2 if absf(rate) >= TREND_FAST else 1) * (1 if rate > 0.0 else -1)


## 0.31+ (playtest: "Ask to learn glimmer - what does glimmer do?"): what holding a request
## row says: what a spell does and its price, what a skill is for.
func _request_more(req: String) -> String:
	if req == "chat":   # 0.99 (chat_wears)
		return "The day's first chat with someone counts in full: regard, mood, Social practice, and the news passed. Each more that day counts half the last, and after three you've talked enough until tomorrow."
	if req == "befriend":   # 0.99 (befriend_odds): the chance the ask rolls (Requests.befriend_chance)
		return "Once they think %d of you, they may say yes: the chance is 50%% and half their regard (at most 97%%). Turned down, they think a little less of being asked; ask again in a day or two." % int(Requests.FRIEND_OPINION)
	if req.begins_with("teach_plan:"):   # 0.35
		var t := req.get_slice(":", 1)
		if defs.has("structures", t):
			var d: Dictionary = defs.get_def("structures", t)
			return "%s. Needs %s; %s of work.\n\n%s" % [d.label, Building.materials_words(defs, _inputs(d)), _duration(int(float(d.build.labour_hours) * 60)), PlainNotes.of(String(d.get("notes", "")))]
	if req.begins_with("teach_recipe:"):   # 0.68
		var rp := req.get_slice(":", 1)
		if defs.has("processes", rp):
			var rd: Dictionary = defs.get_def("processes", rp)
			return "%s: %s.\n\nKnowing it is yours for good; how well you make it is your %s." % [String(rd.label), _recipe_line(rd), String(defs.get_def("skills", String(rd.get("skill", "crafting"))).get("label", "skill")).to_lower()]
	if req.begins_with("teach_spell:"):
		var sp := req.get_slice(":", 1)
		if defs.has("spells", sp):
			return "%s\n\nThe price of knowing it: %s.\n\n%s" % [Magic.effect_words(defs, sp), Magic.learn_words(defs, sp), PlainNotes.of(String(defs.get_def("spells", sp).get("notes", "")))]
	if req.begins_with("pay_teach:"):   # 1.0 (sim/systems/surplus.gd)
		return "A short lesson, paid for in coin or food that keeps from your pack. It counts toward the skill at once, as any lesson does."
	if req.begins_with("teach:"):
		var sk := req.get_slice(":", 1)
		if defs.has("skills", sk):
			var uses := PackedStringArray()
			for pid in defs.ids("processes"):
				if String(defs.get_def("processes", pid).get("skill", "")) == sk:
					uses.append(String(defs.get_def("processes", pid).label).to_lower())
			return "%s is used for: %s." % [String(defs.get_def("skills", sk).label), ", ".join(uses.slice(0, 10)) if not uses.is_empty() else "nothing yet"]
	return ""


## 0.31+: where the upper needs stand and why (they aren't chips on the top bar).
func _standing_notes(pc) -> void:
	var Standing = load("res://sim/systems/standing.gd")
	for id in defs.ids("needs"):
		var d: Dictionary = defs.get_def("needs", id)
		if bool(d.get("on_hud", true)):
			continue
		var st := Needs.stage_of(defs, pc, id)
		var level := float(pc.needs.get(id, 100.0))
		var stage_w := String(st.get("label", "")).to_lower()
		var c: Dictionary = d.change
		# 0.39: each is one row (the level on a bar, a few words under it, the reasons behind a
		# tap). A driver sets `sub` and `body` here; lines that follow the row go in the match
		# after it. A need with no arm (a new one) still gets its row, from its notes.
		var sub := stage_w
		var body := PlainNotes.of(String(d.get("notes", "")))
		var Purpose = load("res://sim/systems/purpose.gd")
		match String(c.driver):
			"from_safety":
				var p: Dictionary = Standing.safety(world, defs, pc, c)
				var bits := PackedStringArray()
				for k in [["shelter", "a bed under a roof"], ["fire", "a lit fire at home"], ["walls", "the walls about you"], ["watch", "a watchtower at home"], ["light", "lamps lit about home at night"], ["health", "whole and well"], ["threat", "danger near"], ["word", "word of trouble near home"]]:
					if p.has(k[0]):
						bits.append("%s %+d" % [k[1], roundi(float(p[k[0]]))])
				sub = ("%s · " % stage_w if stage_w != "" else "") + "settles toward %d" % roundi(float(p.target))
				body = "Settles toward %d: %s. Danger brings it down fast; feeling safe comes back slowly." % [roundi(float(p.target)), ", ".join(bits) if not bits.is_empty() else "nothing to feel safe in"]
			"from_goal":   # 0.31+: tier 5, a life's aim
				var g: Dictionary = Purpose.goal_of(pc)
				var done: Array = pc.ai.get("achieved", [])
				# 0.79 (the designer: "nowhere does it actually say what I have to do and how far along I am"): what it asks, in numbers (AimText.asks)
				sub = "no purpose in life yet" if g.is_empty() else "living for: %s · %s" % [_goal_words(g), AimText.asks(world, defs, pc, g)]
				body = ("You have no purpose in life yet. Choose one: having one, and getting closer to it, is a quiet strength." if g.is_empty()
						else "Living for: %s.\n%s (%d%% of the way there)." % [_goal_words(g), AimText.asks(world, defs, pc, g), roundi(Purpose.progress(world, defs, pc, g) * 100.0)]) + \
						(("\n\nReaching it: %s." % Words.and_list(AimText.reward_bits(defs, String(g.id), String(g.get("skill", ""))))) if not g.is_empty() and not AimText.reward_bits(defs, String(g.id)).is_empty() else "") + \
						(("\n\nReached: %s." % Words.and_list(done.map(func(a): return String(defs.get_def("goals", String(a.id)).get("label", a.id)).to_lower()))) if not done.is_empty() else "")
			"from_regard":
				var p: Dictionary = Standing.esteem(world, pc, c)
				sub = ("%s · " % stage_w if stage_w != "" else "") + "settles toward %d" % roundi(float(p.target))
				body = "Settles toward %d: what people think of you on the whole (%+d), %d who think well of you, and the best you are at something (%+d). Kindness, gifts, keeping your word, and mastering a skill all raise it." % [roundi(float(p.target)), roundi(float(p.avg)), int(p.admirers), roundi(float(p.mastery))]
			"from_comfort":   # 0.39: expectations (systems/comfort.gd)
				var cp: Dictionary = load("res://sim/systems/comfort.gd").parts(world, defs, pc, c)
				sub = ("%s · " % _stage_said(pc, id, stage_w, true) if stage_w != "" else "") + "settles toward %d" % roundi(float(cp.target))   # 0.91: what is wanted, said
				body = _comfort_words(pc, c)
		sheet.stat(String(d.label), str(roundi(level)), level / 100.0, sub, body, Palette.GOOD if level >= 60.0 else (Palette.HEARTH if level >= 30.0 else Palette.DANGER))
		match String(c.driver):
			"from_goal":
				var g: Dictionary = Purpose.goal_of(pc)
				_aim_rows(pc, g)   # 0.76: your title, the step you're on, the road on
				var on: Array = Aims.continuations(world, defs, pc) if g.is_empty() else []
				var open: Array = Purpose.choices(world, defs, pc).filter(func(x): return not x in on)
				if not open.is_empty():
					sheet.begin_fold("%s (%d)" % [("Choose what you're living for" if on.is_empty() else "Or start on another road") if g.is_empty() else "Change your purpose", open.size()], "goal")
					for gid in open:
						var goal_id: String = gid
						var gd: Dictionary = defs.get_def("goals", gid)
						var preview := {"id": gid, "skill": Purpose.best_skill(pc) if String(gd.kind) == "skill_level" else ""}
						_purpose_action(_goal_words(preview), AimText.asks(world, defs, pc, preview), true, func():   # 0.79: what it would ask (0.84: and only that)
							_command({"type": "set_goal", "goal": goal_id})
							_open_character(), goal_id, String(preview.skill))
					sheet.end_fold()


## 0.76 (systems/aims.gd): the life's path on the Character sheet: the title you go by, the step
## you're on as chips, the day's luck as a quiet line (never a toast or the bell); then the road on from what you've reached ("The road forks",
## each way with what it brings), each a tap to take it up.
func _aim_rows(pc, g: Dictionary) -> void:
	var Purpose = load("res://sim/systems/purpose.gd")
	var chips := []
	var ttl := Aims.title(defs, pc)
	if ttl != "":
		chips.append({"text": ttl, "colour": Palette.GOOD, "title": "Known as", "body": "Known as %s, for what you've reached. People at home think the better of you for it." % ttl})
	elif Apprentice.title(defs, pc) != "":   # 0.99: the apprenticeship's title until then
		chips.append({"text": Apprentice.title(defs, pc), "colour": Palette.GOOD, "title": "Known as", "body": "You were %s: %s. A reached aim brings a title of its own." % [Apprentice.title(defs, pc), Apprentice.label(defs, Apprentice.taken(pc)).to_lower()]})
	if not g.is_empty() and AimText.step_words(defs, String(g.id)) != "":
		chips.append({"text": AimText.step_words(defs, String(g.id)), "title": "The road", "body": "%s on this road. Each step reached brings a title and something that stays with you; some roads fork." % AimText.step_words(defs, String(g.id))})
	if not chips.is_empty():
		sheet.chips(chips)
	var l: Dictionary = pc.ai.get("luck", {})
	if not l.is_empty() and not g.is_empty():
		var lw := AimText.BEGINNER if int(l.get("b", 0)) == 1 else AimText.luck(defs, String(l.get("k", "")), String(l.get("sk", "")))
		if lw != "":
			sheet.note(lw, Palette.MUTED)
	var on: Array = Aims.continuations(world, defs, pc)
	if on.is_empty() or not g.is_empty():   # (holding a purpose, the other way is under Change your purpose)
		return
	sheet.heading("The road forks" if on.size() > 1 else "The road goes on")
	for gid in on:
		var goal_id: String = gid
		var gd: Dictionary = defs.get_def("goals", goal_id)
		var carried := Aims.carried_skill(defs, pc, goal_id)
		var preview := {"id": goal_id, "skill": carried if carried != "" else (Purpose.best_skill(pc) if String(gd.kind) == "skill_level" else "")}
		_purpose_action(_cap(_goal_words(preview)), AimText.asks(world, defs, pc, preview),   # 0.79: what it would ask (0.84: what it brings is held for)
				g.is_empty() or String(g.get("id", "")) != goal_id, func():
					_command({"type": "set_goal", "goal": goal_id})
					_open_character(), goal_id, carried)


## 0.84 (words; the designer: a purpose's row said its goal twice, "3 friends: 2 so far. Three
## friends."): the row says only what it asks (AimText.asks); the rest of the data's notes (the dark
## path's warning) and what reaching it brings are its long-press card (`_purpose_more`), as a held
## row's card is anywhere (Sheet.describe, with the folded corner).
func _purpose_action(text: String, asks: String, enabled: bool, act: Callable, gid: String, skill: String) -> Button:
	var more := _purpose_more(gid, skill)
	if asks.length() > Sheet.SUB_SHORT:   # (cut short on the row: the card says all of it)
		return sheet.action(text, asks, enabled, act, more)
	var b := sheet.action(text, asks, enabled, act)
	if more != "":
		var wb: WeakRef = weakref(b)
		UI.long_press(b, func(): sheet.describe(text, more, null, wb.get_ref()), true)
		b.add_child(Sheet.DogEar.new())
	return b


func _purpose_more(gid: String, skill: String) -> String:
	var parts := PackedStringArray()
	var notes := PlainNotes.of(String(defs.get_def("goals", gid).get("notes", ""))).strip_edges()
	if notes != "":
		parts.append(notes)
	var bits := AimText.reward_bits(defs, gid, skill)
	if not bits.is_empty():
		parts.append("Reaching it: %s." % Words.and_list(bits))
	return "\n\n".join(parts)


## 0.39: what Comfort settles toward, in words: what home's standing leads them to expect,
## what's missing and what it costs, and what they have.
## 0.91 (the designer: "'Wanting' on yourself or another person: make it immediately obvious WHAT is
## wanted"): what someone's comfort lacks, shortest first in words ("a bed of their own", "decent
## clothes"), from Comfort.parts; [] when nothing is (or comfort isn't a need). `yours`: "your own".
func _wanting_what(e, yours := false) -> PackedStringArray:
	var out := PackedStringArray()
	for id in defs.ids("needs"):
		var d: Dictionary = defs.get_def("needs", id)
		if String(d.get("change", {}).get("driver", "")) != "from_comfort":
			continue
		var p: Dictionary = load("res://sim/systems/comfort.gd").parts(world, defs, e, d.change)
		var band: int = int(p.get("band", 0))
		var names := {"bed": "a bed of %s own" % ("your" if yours else "their"), "roof": "a better roof" if band < 4 else "a stone roof", "clothes": "decent clothes",
				"variety": "food that varies", "feast": "a feast now and then"}
		for k in ["bed", "roof", "clothes", "variety", "feast"]:
			if p.has(k) and float(p[k]) < 0.0:
				out.append(String(names[k]))
	return out


## "Wanting" said with what: "Wanting a bed of their own, decent clothes" (the stage's own word alone if nothing is named).
func _stage_said(e, id: String, stage_w: String, yours := false) -> String:
	if String(defs.get_def("needs", id).get("change", {}).get("driver", "")) != "from_comfort":
		return stage_w
	var what := _wanting_what(e, yours)
	return stage_w if what.is_empty() else "%s %s" % [stage_w, ", ".join(what)]


func _comfort_words(e, c: Dictionary) -> String:
	var Comfort = load("res://sim/systems/comfort.gd")
	var Prosperity = load("res://sim/systems/prosperity.gd")
	var p: Dictionary = Comfort.parts(world, defs, e, c)
	var band: int = int(p.band)
	var lead := "Home is %s, so you expect %s." % [String(Prosperity.LABELS[band]), ["little", "a little", "more", "a good deal", "the best"][clampi(band, 0, 4)]]
	var lack := PackedStringArray()
	var have := PackedStringArray()
	var ago: int = int(p.feast_ago)
	var feast_words := "none yet" if ago < 0 else ("today" if ago == 0 else "%d day%s ago" % [ago, "" if ago == 1 else "s"])
	var names := {"bed": "a bed of your own", "roof": "a roof that keeps the weather out" if band < 4 else "a stone roof", "clothes": "decent clothes",
			"variety": "food that varies (%s of %s kinds lately)" % [_num(float(p.variety_n)), _num(float(p.variety_want))], "feast": "a feast now and then (the last: %s)" % feast_words}
	for k in ["bed", "roof", "clothes", "variety", "feast"]:
		if p.has(k):
			lack.append("%s %+d" % [names[k], roundi(float(p[k]))])
		elif p.have.has(k):
			have.append(String(names[k]).get_slice(" (", 0))
	if p.has("paths"):   # 0.88: good paths about home, a little more than expected
		have.append("paths laid about home %+d" % roundi(float(p.paths)))
	var out := "Settles toward %d. %s" % [roundi(float(p.target)), lead]
	if not lack.is_empty():
		out += " Wanting: %s." % Words.and_list(lack)
	if not have.is_empty():
		out += " Has: %s." % Words.and_list(have)
	if p.has("feast") or p.has("variety"):
		out += " A feast at the hearth meets both for a while."
	return out


func _open_skills() -> void:
	var pc := world.pc_entity()
	sheet.open("%s's skills" % pc.name)
	_skills_tabs("skills")
	# 0.99 (skills_no_how; the designer: "remove "How skills grow", people can check the Help menu"): no
	# rule on the page; Help → Skills has it.
	# 0.23 (playtest: "a wall of text"; "tell me what I can do when I level up"): a card a
	# skill, the ones you have first, each with how far the next level is and what the
	# levels ahead will give.
	var have := []
	var gated := []
	var rest := []
	for id in defs.listed("skills"):
		var d: Dictionary = defs.get_def("skills", id)
		if pc.skills.has(id) and float(pc.skills[id]) > 0.0:
			have.append(id)
		elif bool(d.get("taught_gated", false)) and not pc.skills.has(id):
			gated.append(id)
		else:
			rest.append(id)
	have.sort_custom(func(a, b): return float(pc.skills[a]) > float(pc.skills[b]) or (float(pc.skills[a]) == float(pc.skills[b]) and a < b))
	for id in have:
		sheet.add(_skill_card(pc, id))
	if not gated.is_empty():
		sheet.heading("To be taught")
		for id in gated:
			sheet.add(_skill_card(pc, id))
	if not rest.is_empty():
		sheet.begin_fold("Not started (%d)" % rest.size(), "rest")
		for id in rest:
			sheet.add(_skill_card(pc, id))
		sheet.end_fold()
	sheet.fit(0.8)


## One skill as a card: its name and level, a bar to the next level, what the levels ahead
## give, and what it's for.
func _skill_card(pc, id: String) -> Control:
	var cfg: Dictionary = defs.config.skills
	var d: Dictionary = defs.get_def("skills", id)
	var known: bool = pc.skills.has(id)
	var gated: bool = bool(d.get("taught_gated", false)) and not known
	var level: float = maxf(0.0, float(pc.skills.get(id, 0.0)))
	var card := PanelContainer.new()
	var sb := UI.frame(Palette.PANEL_HI if not gated else Palette.PANEL)
	sb.set_content_margin_all(8)
	sb.shadow_size = 0
	sb.border_color = Palette.BORDER
	sb.set_border_width_all(1)
	card.add_theme_stylebox_override("panel", sb)
	card.mouse_filter = Control.MOUSE_FILTER_PASS
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 3)
	box.mouse_filter = Control.MOUSE_FILTER_PASS
	card.add_child(box)
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 8)
	var pic := TextureRect.new()   # 0.82 (the designer: "Skills: icon per skill"): its picture before its name
	pic.texture = Pictures.skill(defs, id)
	pic.custom_minimum_size = Vector2(24, 24)
	pic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	pic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	pic.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	pic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pic.modulate = Color(1, 1, 1, 0.5) if gated else Color.WHITE
	pic.set_meta("skill_icon", id)
	head.add_child(pic)
	var name := UI.label(d.label, 16, Palette.HEARTH)
	name.autowrap_mode = TextServer.AUTOWRAP_OFF
	name.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(name)
	var next_at := UI.label("", 13, Palette.MUTED)   # 0.65 (phase 2): the time to the next level, a number beside the level
	next_at.autowrap_mode = TextServer.AUTOWRAP_OFF
	head.add_child(next_at)
	var right := UI.label("", 16, Palette.TEXT)
	right.autowrap_mode = TextServer.AUTOWRAP_OFF
	right.add_theme_font_override("font", UI.font(700))
	head.add_child(right)
	box.add_child(head)
	var more := PackedStringArray()   # what a tap on the card shows
	var bar := ProgressBar.new()
	bar.show_percentage = false
	bar.custom_minimum_size = Vector2(0, 6)
	bar.max_value = 1.0
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var track := StyleBoxFlat.new()
	track.bg_color = Palette.BORDER
	bar.add_theme_stylebox_override("background", track)
	var fill := StyleBoxFlat.new()
	fill.bg_color = Palette.PROGRESS   # 0.82 (the designer: "the bar... in blue"): progress to the next level (or, to be taught, toward the skill)
	bar.set_meta("progress", true)
	bar.add_theme_stylebox_override("fill", fill)
	box.add_child(bar)
	if gated:
		var need: float = float(d.get("teaching_hours_to_unlock", 1))
		var got: float = float(pc.learning.get(id, 0.0))
		right.text = "%s/%sh" % [_num(snappedf(got, 0.1)), _num(need)]
		bar.value = clampf(got / maxf(need, 0.01), 0.0, 1.0)
		var teachers := _who_knows(id)
		var said := "%s of %s hours taught. %s" % [_num(snappedf(got, 0.1)), _num(need), ("Ask %s." % teachers) if teachers != "" else "Nobody you know has it."]
		box.add_child(UI.label(("Ask %s" % teachers) if teachers != "" else "Nobody you know has it", 13, Palette.TEXT))
		more.append(said)
	else:
		var whole := int(floorf(level))
		right.text = "%d" % whole
		bar.value = level - whole
		if level < float(cfg.max_level):
			var hours: float = (float(whole + 1) - level) / maxf(float(cfg.xp_per_hour) * Work.beginners_mult(defs, id, level), 0.0001)   # 0.60: a gathering skill quick at first, slow toward mastery
			next_at.text = "%s to %d" % [_duration(int(hours * 60.0)), whole + 1]
			more.append("Level %d, %d of %d xp to the next. Level %d in about %s of practice." % [whole, roundi((level - whole) * XP_PER_LEVEL), int(XP_PER_LEVEL), whole + 1, _duration(int(hours * 60.0))])
		else:
			more.append("As good as anyone gets.")
	var ahead := _skill_ahead(id, level)
	if not ahead.is_empty():   # the nearest gain on the card; all of them in its card
		box.add_child(UI.label(ahead[0], 13, Palette.GOOD))
		more.append("\n".join(ahead))
	var uses := _skill_uses(id)
	if uses != "":
		more.append(uses)
	var title := String(d.label)
	var body := "\n\n".join(more)
	sheet._tap_to(card, func(): sheet.describe(title, body))
	return card


## What the levels ahead give, in things rather than percentages: the next whole item a
## round of each kind of work will yield and the level it comes at (nearest first, three at
## most), and for fighting the next whole point on a blow.
func _skill_ahead(id: String, level: float) -> PackedStringArray:
	var cfg: Dictionary = defs.config.skills
	var y0: float = float(cfg.yield_at_zero)
	var per: float = float(cfg.yield_per_level)
	var top: float = float(cfg.max_level)
	var found := []
	for pid in defs.listed("processes"):
		var d: Dictionary = defs.get_def("processes", pid)
		if d.get("skill", "") != id or d.outputs.is_empty():
			continue
		var out: Dictionary = d.outputs[0]
		var qty: float = float(out.qty)
		var curve: Dictionary = Work.curve_of(defs, d)   # 0.60: a gathering's own curve, little at first, most through the middle
		var now_n: float = qty * Work.skill_mult(defs, d, level)   # (0.35: elsewhere, past 20 each level counts for less)
		var next_n: int = int(floorf(now_n + 0.0001)) + 1
		var at: float = Work.curve_level_for(defs, curve, float(next_n) / qty) if not curve.is_empty() \
				else Work.level_for_effective(defs, (float(next_n) / qty - y0) / maxf(per, 0.00001))
		if at > level and at <= top:
			found.append([int(ceilf(at - 0.0001)), "%s: %d %s a round from level %d (about %s now)" % [d.label, next_n,
					String(defs.get_def("items", out.item).label).to_lower(), int(ceilf(at - 0.0001)), _num(snappedf(now_n, 0.1))]])
	found.sort_custom(func(a, b): return a[0] < b[0] or (a[0] == b[0] and String(a[1]) < String(b[1])))
	var lines := PackedStringArray()
	for f in found.slice(0, 3):
		lines.append(String(f[1]))
	for pid in defs.listed("processes"):   # 0.60: a find that comes only with skill (a snarer's pelt)
		var d: Dictionary = defs.get_def("processes", pid)
		if d.get("skill", "") != id:
			continue
		for f in d.get("finds", []):
			if not f.has("by_level"):
				continue
			var who := {"skills": {id: level}}
			var now_p: float = Work.find_chance(defs, who, d, f)
			var ahead: float = minf(top, floorf(level / 10.0) * 10.0 + 10.0)
			who.skills[id] = ahead
			lines.append("%s: a %s with %d%% of rounds now (%d%% at level %d)" % [d.label, String(defs.get_def("items", String(f.item)).label).to_lower(),
					roundi(now_p * 100.0), roundi(Work.find_chance(defs, who, d, f) * 100.0), int(ahead)])
	if id in ["melee", "ranged"]:
		var bonus := int(floorf(Work.effective_level(defs, level) / 4.0))
		var next_lv: float = Work.level_for_effective(defs, float((bonus + 1) * 4))
		var next_at: int = int(ceilf(next_lv - 0.0001)) if next_lv < INF else int(top) + 1
		if next_at <= int(top):
			lines.append("+%d on every %s from level %d (now +%d)" % [bonus + 1, "blow" if id == "melee" else "shot", next_at, bonus])
	lines.append_array(Quality.skill_lines(defs, id, level))  # 0.30: the chance of good and fine work, and of saving materials
	return lines


## What a skill is for, from the data: the processes that use it, and the systems that read it.
func _skill_uses(id: String) -> String:
	var bits := PackedStringArray()
	for pid in defs.listed("processes"):
		var d: Dictionary = defs.get_def("processes", pid)
		if d.get("skill", "") == id and not Livestock.is_feed(d):   # (0.79: feeding is no work)
			bits.append(String(d.label).to_lower())
	for sid in defs.listed("structures"):
		var d: Dictionary = defs.get_def("structures", sid)
		if d.get("build", {}).get("skill", "") == id:
			bits.append("building a %s" % String(d.label).to_lower())
	match id:
		"melee":
			bits.append("hand to hand: a quarter of the level is added to each blow (past 20, each level counts for less)")
		"ranged":
			bits.append("slings and bolts: a quarter of the level is added to each shot (past 20, each level counts for less)")
		"medicine":
			bits.append("treating injuries and sickness in time")
		"magic":
			bits.append("learning and casting spells")
		"social":
			bits.append("getting on with people")
		"hunting":
			bits.append("a kill is an hour of practice")
	return _cap(Words.and_list(bits)) + "." if not bits.is_empty() else ""


func _skill_has_yield(id: String) -> bool:
	for pid in defs.listed("processes"):
		var d: Dictionary = defs.get_def("processes", pid)
		if d.get("skill", "") == id and not d.outputs.is_empty():
			return true
	return false


func _who_knows(id: String) -> String:
	var names := PackedStringArray()
	for eid in world.entity_ids():
		var e = world.entities[eid]
		if e.kind == "person" and e.alive and eid != world.pc and float(e.skills.get(id, 0.0)) >= 1.0:
			names.append(e.name)
	return ", ".join(names)


# --- sound (0.14) ------------------------------------------------------------------------

## The sound an event makes, if it's the player's or happens in earshot (10 tiles).
func _sound_event(ev: Dictionary, mine: bool) -> void:
	var pc := world.pc_entity()
	var who: Array = ev.get("who", [])
	var near := mine
	for id in who:
		var e = world.entities.get(int(id))
		if e != null and e.pos != null and pc.pos != null and maxi(absi(e.pos.x - pc.pos.x), absi(e.pos.y - pc.pos.y)) <= 10:
			near = true
	if not near:
		return
	var quiet := 0.0 if mine else -8.0
	var d: Dictionary = ev.data
	match ev.kind:
		"made":
			Sound.sfx("made", quiet, 0.05)
		"stored":
			Sound.sfx("put", quiet, 0.05)
		"took":
			Sound.sfx("take", quiet, 0.05)
		"satisfied":
			Sound.sfx("drink" if defs.get_def("needs", String(d.get("need", ""))).get("satisfied_by", "") == "hydration" else "eat", quiet, 0.05)
		"built":
			Sound.sfx("built", quiet)
		"learned", "learned_spell", "learned_recipe":
			if mine:
				Sound.sfx("learned")
		"kept_word", "recovered", "offer_accepted", "bond_formed":
			if mine or who.has(pc.id):
				Sound.sfx("good", -4.0)
		"obligation_broken", "promise_broken", "fell_ill", "injured", "crop_failed", "livestock_killed", "raided", "witnessed_dark":
			if mine or who.has(pc.id) or ev.kind in ["raided", "livestock_killed", "crop_failed"]:
				Sound.sfx("bad", -3.0)
		"petitioned":   # 0.39
			Sound.sfx("message", -4.0)
		"rumour", "offered", "animals_came", "heard":
			if ev.kind != "heard" or bool(ev.data.get("loud", false)):
				Sound.sfx("event" if ev.kind in ["rumour", "heard"] else "message", -4.0)
		"traded", "bought_animal":
			Sound.sfx("trade")
		"tamed_animal":   # 0.38
			if mine:
				Sound.sfx("good", -4.0)
		"attacked":
			var attacker = world.entities.get(int(who[0]))
			if String(d.get("spell", "")) != "":
				Sound.sfx("bolt", quiet)
			elif String(d.get("method", "")) == "ranged":
				Sound.sfx("sling", quiet)
			elif attacker != null and attacker.kind == "animal":
				Sound.sfx("bite_%d" % (1 + int(ev.t / 10) % 2), quiet, 0.08)
			else:
				Sound.sfx("hit_%d" % (1 + int(ev.t / 10) % 3), quiet, 0.08)
		"cast":
			Sound.sfx("cast", quiet)
		"engaged":
			if who.size() > 1 and int(who[1]) == pc.id:
				Sound.sfx("alarm", -4.0)
		"fled", "morale_broke":
			pass
		"killed":
			# 0.96 (the designer: "wolves make a person's death sound when they die"): the event says
			# which beast it was; the carcass may be gone already (buried at once), so not the entity
			Sound.sfx(kill_sound(ev, world), quiet)
		"died":
			if mine:
				Sound.sfx("died")
		"woke":
			if mine and Clock.daylight(world.time, defs.config.calendar) > 0.0:
				Sound.sfx("dawn", -6.0)



## 0.96 (the designer: "the Wait button's label matches the current action, including resumable
## ones: Building/Build, Hunting/Hunt"): the verb of what the player is at (a run of work, its
## process's first word, "Make" as Craft; a spell worked over time, a tent, a plan studied or
## written, a path laid, a building), going or left owing when time stopped; "" for the plain words.
## 1.2 (wait_button_next; the designer: a text label for what a tap will do, "and the icon to match"):
## the picture on the big left button for `act` (what `_refresh_hud` names it): the hourglass to wait,
## the hammer to build, the talk bubble, the skills book to learn, the sword to fight, the boot to walk,
## and for work what it makes (Dig over the roots), else the picture of its skill. A key for
## `hud.show_hold_icon`: "stat:<id>", "item:<id>", or "skill:<id>"; "pause" while time runs.
func hold_icon_key(pc, act: String) -> String:
	match act:
		"build":
			return "stat:tool"
		"talk":
			return "stat:talk"
		"learn":
			return "stat:skills"
		"fight":
			return "stat:melee"
		"walk":
			return "stat:pace"
		"work":
			var sk := ""
			if pc.action != null and String(pc.action.type) == "work":
				var pd: Dictionary = defs.get_def("processes", String(pc.action.get("process", "")))
				var outs: Array = pd.get("outputs", [])
				if not outs.is_empty() and defs.has("items", String(outs[0].get("item", ""))):
					return "item:" + String(outs[0].item)   # what it makes: Dig under the roots
				sk = String(pd.get("skill", ""))
			elif pc.action != null and String(pc.action.type) == "channel":
				sk = "magic"
			return ("skill:" + sk) if sk != "" else "stat:tool"
	return "stat:time"


func hold_verb(pc) -> String:
	if pc.action == null:
		return ""
	match String(pc.action.type):
		"work":
			var label := String(defs.get_def("processes", String(pc.action.get("process", ""))).get("label", ""))
			var v := label.get_slice(" ", 0)
			return "Craft" if v == "Make" else v
		"build":
			return "Build"
		"lay_path":
			return "Lay"
		"pitch":
			return "Strike" if pc.action.has("strike") else "Pitch"
		"study":
			return "Study"
		"force_chest":   # 0.99
			return "Force"
		"write":
			return "Write"
		"channel":
			return "Cast"
		"unmake":
			return "Unmake"
	return ""


## 0.96 (the designer: "longships make a running (footsteps) sound when sailing"): footsteps only
## on foot: none aboard a raft or a longship (at the helm or a seat), the water carries them.
static func steps_heard(e) -> bool:
	return not Rafts.aboard(e)


## 0.96: a kill's sound: a beast's death for a beast (the event's `animal`), else a person's.
static func kill_sound(ev: Dictionary, w = null) -> String:
	if String(ev.get("data", {}).get("animal", "")) != "":
		return "death_animal"
	var who: Array = ev.get("who", [])
	var victim = w.entities.get(int(who[1])) if w != null and who.size() > 1 else null
	return "death_animal" if victim != null and victim.kind == "animal" else "death"


# --- 0.46: remedies and poison (sim/systems/remedies.gd, poison.gd) ------------------------------

## What a dose does, in words ("for two days a sickness at its height breaks 3x as often; ...").
func _remedy_words(item: String, q := 0) -> String:
	var s: Dictionary = Remedies.spec(defs, item)
	if s.is_empty():
		return ""
	var pot := Remedies.potency(q)
	var bits := PackedStringArray()
	var days := float(s.get("days", 1.0))
	var for_days := "for %s" % ("a day" if days <= 1.0 else "%s days" % _num(days))
	if s.has("breaks"):
		bits.append("%s a sickness at its height breaks %sx as often" % [for_days, _num(snappedf(1.0 + (float(s.breaks) - 1.0) * pot, 0.01))])
	if s.has("pulls_through"):
		bits.append("someone sinking is %sx as likely to pull through" % _num(snappedf(1.0 + (float(s.pulls_through) - 1.0) * pot, 0.01)))
	if s.has("cures"):
		bits.append("purges %s at once" % Work.list_words(s.cures.map(func(c): return String(defs.get_def("diseases", String(c)).label).to_lower())))
	if s.get("treats_wounds", false):
		bits.append("a fresh wound that would heal on its own (a deep cut) is closed outright")
	if s.get("keeps", false):
		bits.append("an injury not yet set keeps twice as long for a healer (it never sets a bone)")
	if s.has("mends"):
		bits.append("%s a wound heals %sx as fast" % [for_days, _num(1.0 + maxf(1.0, roundf(float(s.mends) * pot)))])
	if s.has("rest"):
		bits.append("+%d rest (once in %d hours)" % [roundi(float(s.rest) * pot), Remedies.TONIC_HOURS])
	if s.has("mood"):
		bits.append("+%d mood for %s hours" % [roundi(float(s.mood) * pot), _num(float(s.get("mood_hours", 6.0)))])
	if s.get("ends_break", false):
		bits.append("ends a bad spell")
	if s.has("hp"):   # 0.89: a healing draught
		bits.append("in a fight, +%d HP (drunk by itself once you're below half)" % maxi(1, roundi(float(s.hp) * pot)))
	return "%s: %s." % ["Drunk" if String(s.use) == "drink" else "Put on", "; ".join(bits)]


## The remedies the player carries, each to drink or put on (Here; on Now only those that
## would help). Returns how many would help now.
func _remedy_rows(back: Callable) -> int:
	var pc := world.pc_entity()
	var items := []
	for st in pc.inventory:
		if Remedies.is_remedy(defs, String(st.item)) and not String(st.item) in items:
			items.append(String(st.item))
	if items.is_empty():
		return 0
	var good := items.filter(func(it): return Remedies.refusal(world, defs, pc, it) == "")
	sheet.heading("Remedies")
	for it in items:
		var why: String = Remedies.refusal(world, defs, pc, it)
		var item_id: String = it
		var use := String(Remedies.spec(defs, it).use)
		sheet.next_icon = UI.icon(defs, it)
		sheet.action("%s %s (you have %d)" % ["Drink" if use == "drink" else "Put on", EventText._a_thing(defs, it), Inventory.count(pc.inventory, it)],
				why if why != "" else _remedy_words(it, Inventory.best_grade(pc.inventory, it)), why == "", func():
					_command({"type": "dose", "item": item_id})
					back.call())
	return good.size()


## Talk sheet: a remedy the player carries that would help them now, given beside them.
func _give_remedy_rows(who, near: bool) -> void:
	var pc := world.pc_entity()
	if who == pc:
		return
	var who_id: int = who.id
	for st in pc.inventory:
		var it := String(st.item)
		if not Remedies.is_remedy(defs, it) or Remedies.refusal(world, defs, who, it) != "":
			continue
		var use := String(Remedies.spec(defs, it).use)
		sheet.next_icon = UI.icon(defs, it)
		sheet.action("%s %s %s" % ["Give" if use == "drink" else "Put", EventText._a_thing(defs, it), ("to " + who.name) if use == "drink" else ("on " + who.name + "'s hurt")],
				"Walk over first." if not near else _remedy_words(it, int(st.get("q", 0))), near, func():
					var err := Commands.apply(world, defs, {"type": "dose", "item": it, "target": who_id})
					if err != "":
						hud.toast(err, Palette.TEXT)
					else:
						dirty = true
					_open_talk(world.entities[who_id]))


## The poisoner's craft (the Here tab): notes to read; a weapon to coat; a store or well beside
## you to poison (a second tap, as stealing is). Only for someone who knows it, or holds notes.
## 0.57 (playtest: "I should be able to burn plans, and things like poisoners' notes, in the fire so
## no one else can get them"): beside a lit fire, each writing carried, to burn.
## 0.68 (systems/calligraphy.gd, systems/hemp.gd): the Do list's plans in ink and hemp in the
## water. [plan] "Read: stone bridge"; [plan] "Write a plan" [paper]×2 [ink]×1; [stalks] "Lay in
## the water" ×12 [hourglass] 4 days; [retted] "Lift the hemp" ×12 (ready / 2 days).
## 0.83.3 (the designer: "Move plans (as in calligraphy) to 'Craft' not 'Here'"): the plans are
## Craft's now (reading, writing, maps, taking apart; and a written building plan carried, to read);
## hemp stays with the water, Here (`_hemp_rows`).
func _ink_plan_rows(pc, back: Callable) -> int:
	var n := 0
	var to_read: Array = Calligraphy.readable(world, defs, pc)
	if _has_cast_tab(pc):   # 0.91.1: a spell's scroll is read from Cast (`_spell_scroll_rows`), where spells are
		to_read = to_read.filter(func(k): return Calligraphy.kind_of(String(k)) != Calligraphy.SPELL)
	var can_write: Array = Calligraphy.writable(world, defs, pc) + Calligraphy.scroll_writable(world, defs, pc)   # (0.69.1: and the spells you know)
	var to_unmake := _unmakeable_writing(pc)   # 0.72: plans and scrolls to take apart
	var maps := _map_keys(pc)   # 0.76: a map of what you've seen, about here and all of it
	if not to_read.is_empty() or not can_write.is_empty() or not to_unmake.is_empty() or not maps.is_empty():
		sheet.heading("Plans")
	for key in to_read:
		var k: String = key
		n += 1
		var spell_k: bool = Calligraphy.kind_of(k) == Calligraphy.SPELL   # 0.69.1: a spell scroll, read at the spell's price
		var rw: String = Calligraphy.read_refusal(defs, pc, k)
		sheet.compact({"icon": _plan_icon(k), "words": "Read: %s" % Calligraphy.thing_words(defs, k), "title": Calligraphy.label(defs, k),
				"enabled": rw == "",
				"sub": rw if rw != "" else ("Then the spell is yours, at its price: %s. Reading it uses it up." % Magic.learn_words(defs, Calligraphy.id_of(k)) if spell_k
						else ("Then that land is on your map%s. Reading it uses it up." % (", and what it marks" if not Maps.parse(k).get("caches", []).is_empty() else "")) if Calligraphy.kind_of(k) == Calligraphy.MAP_KIND
						else "Then you know how to %s one. Reading it uses it up." % ("build" if Calligraphy.kind_of(k) == "structure" else "make")),
				"act": func():
					_command({"type": "read", "item": Calligraphy.item_for(k), "plan": k})
					back.call()})
	if not can_write.is_empty():
		var paper := Inventory.count(pc.inventory, Calligraphy.PAPER)
		var ink := Inventory.count(pc.inventory, Calligraphy.INK)
		n += 1 if paper > 0 and ink > 0 else 0
		sheet.compact({"icon": UI.icon(defs, Calligraphy.ITEM), "words": "Write a plan",
				"chips": [{"icon": UI.icon(defs, Calligraphy.PAPER), "text": "×%d" % paper, "tone": "" if paper > 0 else "bad"},
						{"icon": UI.icon(defs, Calligraphy.INK), "text": "×%d" % ink, "tone": "" if ink > 0 else "bad"}],
				"sub": "Of something you know how to make, for someone else to learn from. A sheet of paper and an ink pot a plan.",
				"act": func(): _open_write(back)})
	for mk in maps:   # 0.76: [placeholder, the map it would be]
		var ph: String = mk[0]
		var what: String = mk[1]
		var paper := Inventory.count(pc.inventory, Calligraphy.PAPER)
		var ink := Inventory.count(pc.inventory, Calligraphy.INK)
		var why := Calligraphy.refusal(world, defs, pc, ph)
		var p := Maps.chance(defs, pc)
		n += 1 if why == "" else 0
		sheet.compact({"icon": UI.icon(defs, Maps.ITEM), "words": "Map the land about here" if ph == Calligraphy.MAP_HERE else "Map all you've seen",
				"chips": [{"icon": UI.icon(defs, Calligraphy.PAPER), "text": "×%d" % paper, "tone": "" if paper > 0 else "bad"},
						{"icon": UI.icon(defs, Calligraphy.INK), "text": "×%d" % ink, "tone": "" if ink > 0 else "bad"},
						{"id": "time", "text": _duration(int(Maps.HOURS * 60.0))}, {"text": "%d%%" % roundi(p * 100.0), "tone": "good" if p >= 0.75 else ""}],
				"enabled": why == "",
				"sub": why if why != "" else "%s%s, drawn coarsely. Whoever reads it sees that land on their map; explorers and traders pay for it." % [
						what, (", and the hidden caches you've found" if not Maps.found_by(pc).is_empty() else "")],
				"act": func():
					if _command({"type": "write_plan", "plan": ph}):
						sheet.close()
						_begin()})
	if not to_unmake.is_empty():   # 0.72 (playtest: "take apart plans for a SMALL chance of getting the paper back and a ZERO chance of getting the ink back")
		sheet.begin_fold("Take apart (%d)" % to_unmake.size(), "apart:plans")
		for pair in to_unmake:
			var it: String = pair[0]
			var k: String = pair[1]
			var why: String = Unmake.writing_refusal(world, defs, pc, it, k)
			sheet.next_icon = _plan_icon(k)
			sheet.sure_action("Take apart: %s · %s" % [Calligraphy.thing_words(defs, k), _duration(Unmake.writing_seconds(defs, pc) / 60)],   # (a second tap: it is gone for good)
					why if why != "" else _unmake_writing_words(it), why == "", func():
						if _command({"type": "take_apart", "item": it, "plan": k}):
							sheet.close()
							_begin()
						else:
							back.call())
		sheet.end_fold()
	return n


## 0.68 (systems/hemp.gd): hemp in the water beside you (the Here tab). 0.83.3: apart from the plans,
## which went to Craft.
func _hemp_rows(pc, back: Callable) -> int:
	var n := 0
	var stalks := Inventory.count(pc.inventory, Hemp.STALKS)
	if stalks > 0 and Hemp.water_beside(world, defs, pc.pos).x >= 0:
		n += 1
		var days := Hemp.days_for(world, defs, world.time)
		sheet.heading("Hemp")
		sheet.compact({"icon": UI.icon(defs, Hemp.STALKS), "words": "Lay in the water", "chips": [{"text": "×%d" % mini(stalks, Hemp.MOST)}, {"id": "time", "text": "%d days" % days}],
				"sub": "Weighted down in the water, the stalks rot in about %d days. Lift them out then: left %d days more, they rot." % [days, Hemp.ROT_DAYS],
				"act": func():
					_command({"type": "ret", "qty": stalks})
					back.call()})
	for s in Hemp.soaks_beside(world, defs, pc.pos):
		var sid: int = int(s.id)
		var stt: Dictionary = Hemp.state(world, defs, s)
		n += 1
		var whose := ""
		if int(stt.by) != pc.id and world.entities.has(int(stt.by)):
			whose = "%s's. " % world.entities[int(stt.by)].name
		sheet.compact({"icon": UI.icon(defs, Hemp.RETTED if bool(stt.ready) else Hemp.STALKS), "words": "Lift the hemp",
				"chips": [{"text": "×%d" % int(stt.n)}, {"id": "time", "text": "ready" if bool(stt.ready) else _duration(int(stt.hours) * 60), "tone": "good" if bool(stt.ready) else ""}],
				"sub": whose + ("Retted: lift it out before it rots (%s)." % _duration(int(stt.rots_hours) * 60) if bool(stt.ready) else "Still retting. Lifted now, it is stalks still."),
				"act": func():
					_command({"type": "lift_hemp", "structure": sid})
					back.call()})
	return n


## 0.76: the maps you could write: [[placeholder, words], ...] (none without the map item, or with
## nothing seen). What goes on one is worked out when you begin (not on opening Do: it reads the
## whole explored map).
func _map_keys(pc) -> Array:
	if not defs.has("items", Maps.ITEM) or Explore.share(world, defs) <= 0.0:
		return []
	return [[Calligraphy.MAP_HERE, "The land within about %d tiles of you" % (Maps.AROUND * Maps.SQ + Maps.SQ / 2)],
			[Calligraphy.MAP_ALL, "All the land you've seen (%d%% of it)" % maxi(1, roundi(Explore.share(world, defs) * 100.0))]]


## 0.72: the plans and scrolls you carry, or a store of yours beside you holds, that come apart:
## [[item, key], ...], by their words.
func _unmakeable_writing(pc) -> Array:
	var out := []
	for src in [pc.inventory] + Work.home_stores_beside(world, defs, pc).map(func(st): return st.storage):
		for stk in src:
			var it := String(stk.item)
			var k := Inventory.plan_of(stk)
			if k != "" and Unmake.is_writing(defs, it) and not out.any(func(x): return x[0] == it and x[1] == k):
				out.append([it, k])
	out.sort_custom(func(a, b): return Calligraphy.thing_words(defs, a[1]) < Calligraphy.thing_words(defs, b[1]))
	return out


## 0.72: "The paper comes back 15% of the time; the ink never. The plan is gone either way."
func _unmake_writing_words(item: String) -> String:
	var bits := PackedStringArray()
	var never := PackedStringArray()
	for r in Unmake.writing_returns(defs, item):
		var label := String(defs.get_def("items", String(r[0])).get("label", r[0])).to_lower()
		if float(r[1]) > 0.0:
			bits.append("the %s comes back %d%% of the time" % [label, roundi(float(r[1]) * 100.0)])
		else:
			never.append(label)
	var line := _cap("; ".join(bits)) if not bits.is_empty() else "Nothing comes back"
	if not never.is_empty():
		line += "; the %s never" % " and the ".join(never)
	return line + ". The %s is gone either way." % String(defs.get_def("items", item).get("label", item)).to_lower()


## 0.68: Write a plan: each thing you know that has to be learned, with the chance your hand
## writes it clean; the paper, the ink and your calligraphy at the top.
func _open_write(back: Callable) -> void:
	var pc := world.pc_entity()
	sheet.open("Write a plan")
	sheet.terse = true   # (the rows say it: worth and chance as chips; the words are held for)
	var paper := Inventory.count(pc.inventory, Calligraphy.PAPER)
	var ink := Inventory.count(pc.inventory, Calligraphy.INK)
	sheet.chip_line([{"icon": UI.icon(defs, Calligraphy.PAPER), "text": "×%d" % paper, "tone": "" if paper > 0 else "bad"},
			{"icon": UI.icon(defs, Calligraphy.INK), "text": "×%d" % ink, "tone": "" if ink > 0 else "bad"},
			{"text": "Calligraphy %d" % int(float(pc.skills.get(Calligraphy.SKILL, 0.0)))}, {"id": "time", "text": _duration(int(Calligraphy.WRITE_HOURS * 60.0))}])
	if paper < 1 or ink < 1:
		sheet.note("You need a sheet of paper and an ink pot: paper is made from hemp, and ink from berries at a fire.", Palette.DANGER)
	sheet.note("A spoiled sheet is lost with its ink, and you know at once.", Palette.MUTED)
	_scroll_rows(pc)
	for key in Calligraphy.writable(world, defs, pc):
		var k: String = key
		var p := Calligraphy.chance(defs, pc, k)
		var why := Calligraphy.refusal(world, defs, pc, k)
		var coin_worth := maxi(1, roundi(Calligraphy.value_to(world, defs, null, k) * Calligraphy.UNKNOWN_MULT / Trade.coin_worth(world, defs)))
		sheet.compact({"icon": _plan_icon(k), "words": _cap(Calligraphy.thing_words(defs, k)),
				"chips": [{"icon": UI.icon(defs, "coin"), "text": "%d" % coin_worth}, {"text": "%d%%" % roundi(p * 100.0), "tone": "good" if p >= 0.75 else ("bad" if p < 0.4 else "")}],
				"enabled": why == "", "title": Calligraphy.label(defs, k),
				"sub": why if why != "" else "Written clean %d times in 100; worth about %d coin to someone who doesn't know it." % [roundi(p * 100.0), coin_worth],
				"act": func():
					if _command({"type": "write_plan", "plan": k}):
						sheet.close()
						_begin()})
	sheet.nav("Back", "", true, back)
	sheet.fit()   # 0.98: it never fitted, so it kept the last sheet's height (as Faith did)


## 0.69.1 (playtest: "calligraphy can write spells down too, but super hard: high calligraphy AND high
## magic, and very valuable to trade"): a row a spell you know, first: [scroll] Firebolt [coin] 14
## [hourglass] 6 hr 3%: the chance by the lower of the two skills (Calligraphy.scroll_chance).
func _scroll_rows(pc) -> void:
	var keys: Array = Calligraphy.scroll_writable(world, defs, pc)
	if keys.is_empty():
		return
	var p := Calligraphy.scroll_chance(pc)
	sheet.heading("Spell scrolls · magic %d" % int(float(pc.skills.get(Calligraphy.MAGIC, 0.0))))
	if p < Calligraphy.SCROLL_FROM:
		sheet.note("Very hard below calligraphy %d and magic %d: most come out spoiled." % [int(Calligraphy.SCROLL_AT), int(Calligraphy.SCROLL_AT)], Palette.MUTED)
	for key in keys:
		var k: String = key
		var why := Calligraphy.refusal(world, defs, pc, k)
		var coin_worth := maxi(1, roundi(Calligraphy.value_to(world, defs, null, k) * Calligraphy.UNKNOWN_MULT / Trade.coin_worth(world, defs)))
		sheet.compact({"icon": _plan_icon(k), "words": _cap(Calligraphy.thing_words(defs, k)),
				"chips": [{"icon": UI.icon(defs, "coin"), "text": "%d" % coin_worth}, {"id": "time", "text": _duration(int(Calligraphy.SCROLL_HOURS * 60.0))},
						{"text": "%d%%" % roundi(p * 100.0), "tone": "good" if p >= 0.5 else ("bad" if p < Calligraphy.SCROLL_FROM else "")}],
				"enabled": why == "", "title": Calligraphy.label(defs, k),
				"sub": why if why != "" else "Written clean %d times in 100; worth about %d coin to a mage who doesn't know it." % [roundi(p * 100.0), coin_worth],
				"act": func():
					if _command({"type": "write_plan", "plan": k}):
						sheet.close()
						_begin()})
	if not Calligraphy.writable(world, defs, pc).is_empty():
		sheet.heading("Plans")


## 0.72 (systems/piles.gd; playtest: "As a chore, visitors should tidy piles of stuff left around
## the homestead"): the visitors' chore is yours too. [item] "Tidy into the stores" beside a pile
## at a place; [item] "Put in what you tidied" ×n beside one of that place's stores, or where it goes.
func _tidy_rows(pc, back: Callable) -> int:
	var n := 0
	var shown := false
	for s in Piles.loose(world, defs):
		if s.storage.is_empty() or maxi(absi(int(s.pos[0]) - pc.pos.x), absi(int(s.pos[1]) - pc.pos.y)) > 1:
			continue
		var place := Piles.place_of(world, s)
		if place == "" or not world.place_ids.has(place):
			continue
		var why: String = Piles.pick_up_refusal(world, defs, pc, s)
		if not shown:
			sheet.heading("Tidying")
			shown = true
		n += 1
		var sid: int = int(s.id)
		var mine: bool = Places.home_id(world, pc) == place
		sheet.compact({"icon": UI.icon(defs, String(s.storage[0].item)), "words": "Tidy into the stores", "enabled": why == "",
				"sub": why if why != "" else ("Into %s's stores: what you can carry, each thing where they keep it.%s" % [Places.label(world, place), "" if mine else " They'll think the better of you for it."]),
				"act": func():
					_command({"type": "tidy_pile", "structure": sid})
					back.call()})
	var haul := Piles.haul_words(defs, pc)
	if haul != "":
		var hp := String(pc.ai.haul.get("p", ""))
		if not shown:
			sheet.heading("Tidying")
		var to = null
		for st in world.structures:
			if st.has("storage") and Places.is_store(defs, st) and Places.touches(defs, st, pc.pos) and Piles.put_in_refusal(world, defs, pc, st) == "":
				to = st
				break
		n += 1
		var tid: int = int(to.id) if to != null else -1
		var goes = Piles.deliver_to(world, defs, pc)
		var carried: Array = pc.ai.haul.get("items", {}).keys()
		carried.sort()
		sheet.compact({"icon": UI.icon(defs, String(carried[0])) if not carried.is_empty() else null, "words": "Put in what you tidied", "enabled": to != null,
				"sub": ("%s, into the %s." % [_cap(haul), String(defs.get_def("structures", to.type).label).to_lower()]) if to != null
						else ("%s, for %s's stores%s." % [_cap(haul), Places.label(world, hp), (": it goes in the %s" % String(defs.get_def("structures", goes.type).label).to_lower()) if goes != null else ""]),
				"act": func():
					_command({"type": "haul_in", "structure": tid})
					back.call()})
	return n


func _burn_rows(pc, back: Callable) -> int:
	if Fire.lit_near(world, defs, pc.pos) == null:
		return 0
	var items := []
	var near: Array = Work.at_hand(world, defs, pc)   # 0.99.1: writing in a pile or store beside you goes in too
	var stacks: Array = []
	for list in [pc.inventory] + near.map(func(s): return s.storage):
		stacks.append_array(list)
	for st in stacks:
		var ik := Inventory.key(String(st.item), 0, {}, Inventory.plan_of(st))   # 0.68: a plan of each thing its own row
		if Fire.burnable(defs, String(st.item)) and not ik in items:
			items.append(ik)
	if items.is_empty():
		return 0
	sheet.heading("Into the fire")
	for it in items:
		var item_id: String = Inventory.key_item(it)
		var plan_k: String = Inventory.key_plan(it)
		var n_held := 0
		for list in [pc.inventory] + near.map(func(s): return s.storage):
			n_held += Inventory.count(list, item_id) if plan_k == "" else Inventory.count_plan(list, item_id, plan_k)
		sheet.next_icon = UI.icon(defs, item_id) if plan_k == "" else _plan_icon(plan_k)
		var words := String(defs.get_def("items", item_id).label).to_lower() if plan_k == "" else Calligraphy.label(defs, plan_k).to_lower()
		sheet.action("Burn %s%s" % [words, (" (all %d)" % n_held) if n_held > 1 else ""],
				"Gone for good: nobody can read it after. What you learned from it you keep.", true, func():
			_command({"type": "burn", "item": item_id, "qty": n_held, "plan": plan_k} if plan_k != "" else {"type": "burn", "item": item_id, "qty": n_held})
			back.call())
	return items.size()


## 0.58: the Cast tab's imbuing rows (systems/casting.gd): each staff or idol carried, for each
## spell you know it takes, at twice that spell's price in its needs. 0.65: compact, [staff] "Imbue
## staff: Mend" [rest]−60 "Mend 70%"; what can't be done now goes in the tab's fold.
func _imbue_rows() -> void:
	var pc := world.pc_entity()
	var opts: Array = Casting.imbue_options(world, defs, pc)
	if opts.is_empty():
		return
	sheet.heading("Imbue")
	sheet.more("A staff or idol, for one spell", "Imbuing", "Held, a staff imbued for a spell costs it %d%% of its price, an idol %d%% (a good one less again); a staff takes both hands, an idol one. Imbuing costs twice the spell's own price in its needs, at once. Each cast through one may crack it." % [
			roundi(float(defs.get_def("items", "staff").caster.mult) * 100.0), roundi(float(defs.get_def("items", "idol").caster.mult) * 100.0)])
	for o in opts:
		var item: String = o[0]
		var spell: String = o[1]
		var why: String = o[2]
		var chips := []
		for p in Casting.imbue_costs(defs, spell):
			chips.append(ItemChips.cost(String(p.need), float(p.drain)))
		var made := Casting.item_for(defs, Casting.blank_of(defs, item), spell)
		var mult := float(Casting.block(defs, made).get("mult", 1.0)) if made != "" else 1.0
		chips.append({"icon": Pictures.of(defs, "spell:" + spell), "text": "%d%%" % roundi(mult * 100.0), "tone": "good"})
		_spell_row({"icon": UI.icon(defs, item), "words": "Imbue %s: %s" % [String(defs.get_def("items", item).label).to_lower(), String(defs.get_def("spells", spell).label)],
				"chips": chips, "enabled": why == "", "sub": why if why != "" else Casting.words(defs, made),
				"act": func():
					_command({"type": "imbue", "item": item, "spell": spell})
					_open_magic()})


## 0.64: the Cast tab's Enchant rows (systems/enchant.gd): for each enchantment you know, each thing
## you carry that it takes to, greyed with why not; an enchanted one says what's on it and how long it
## has left. 0.65: [wool cloak] "Warmth-weave: Wool cloak" "1hr" [food]−30 "+4 warmth 30 days".
func _enchant_rows() -> void:
	var pc := world.pc_entity()
	var mine: Array = Enchant.known(defs, pc)
	if mine.is_empty():
		return
	sheet.heading("Enchant")
	sheet.more("Laid on a thing you carry, for weeks", "Enchanting", "An hour's working standing still, laid on one thing you carry. Its price is paid once, at the end, in your own needs, and the land takes twice a cast's strain for a working that lasts. It holds for weeks, then fades. Walk away or fight before the end and it comes to nothing, and costs nothing.")
	for sp in mine:
		var spell_id: String = sp
		var label := String(defs.get_def("spells", sp).label)
		var chips: Array = ItemChips.spell_costs(defs, sp, pc, Strain.cost_mult(world, defs, pc)) + ItemChips.spell_effect(defs, sp)
		var seen := {}
		var any := false
		for st in _sorted_stacks(pc.inventory):
			var item := String(st.item)
			if Enchant.fits(defs, sp, item) != "":
				continue
			var q := Inventory.grade(st)
			var key := "%s|%d|%s" % [item, q, _en_id(st)]
			if seen.has(key):
				continue
			seen[key] = true
			any = true
			var name := _cap(Quality.words(defs, item, q)) + _en_mark(st)
			var why := Enchant.refusal(world, defs, pc, sp, item, q, pc) if not st.has("en") else ("%s already: %s" % [_cap(Enchant.mark(defs, String(st.en.id))), Enchant.card_words(world, defs, st.en)])
			var it_id := item
			var gq := q
			_spell_row({"icon": UI.icon(defs, item), "words": "%s: %s" % [label, name], "time": _duration(Magic.channel_seconds(defs, sp) / 60),
					"chips": chips, "enabled": why == "", "sub": ("%s %s" % [why, Enchant.effect_words(defs, sp)]).strip_edges(),
					"act": func():
						_command({"type": "cast", "spell": spell_id, "item": it_id, "q": gq})
						if Magic.channeling(world.pc_entity()):
							sheet.close()
							_begin()
						else:
							_open_magic()})
		if not any:
			sheet.note("%s: nothing you carry takes it." % label, Palette.MUTED, Pictures.of(defs, "spell:" + spell_id))


func _poison_rows(back: Callable) -> int:
	var pc := world.pc_entity()
	var n := 0
	var notes := []
	for st in pc.inventory:
		if String(defs.get_def("items", String(st.item)).get("teaches_lore", "")) != "" and not Poison.knows(pc, String(defs.get_def("items", String(st.item)).teaches_lore)) and not String(st.item) in notes:
			notes.append(String(st.item))
	for it in notes:
		var why: String = Poison.learn_refusal(defs, pc, String(defs.get_def("items", it).teaches_lore))   # 0.58: a caster's writing wants magic
		var item_id: String = it
		sheet.heading("Writing")
		sheet.next_icon = UI.icon(defs, it)
		sheet.action("Read %s" % String(defs.get_def("items", it).label).to_lower(), why if why != "" else "Few know what's written here. The notes stay with you.", why == "", func():
			_command({"type": "read", "item": item_id})
			back.call())
		n += 1 if why == "" else 0
	if not Poison.knows(pc) or Inventory.count(pc.inventory, Poison.ITEM) <= 0:
		return n
	sheet.heading("Poison (%d vial%s)" % [Inventory.count(pc.inventory, Poison.ITEM), "" if Inventory.count(pc.inventory, Poison.ITEM) == 1 else "s"])
	for kind in ["melee", "ranged"]:
		var h: Dictionary = Arms.hand(defs, pc, kind)
		if h.is_empty() or String(h.get("item", "")) == "":
			continue
		var k: String = kind
		var c: Dictionary = pc.ai.get("coated", {})
		var done: bool = String(c.get("kind", "")) == kind and int(c.get("hits", 0)) > 0
		sheet.next_icon = UI.icon(defs, String(h.item))
		sheet.action("Coat your %s" % String(defs.get_def("items", String(h.item)).label).to_lower(),
				("Coated: %d blow%s left." % [int(c.hits), "" if int(c.hits) == 1 else "s"]) if done else "The next %d blows that land do %d more and sicken whoever they strike." % [Poison.COAT_HITS, Poison.BLOW_DAMAGE],
				not done, func():
					_command({"type": "coat", "kind": k})
					back.call())
		n += 0 if done else 1
	for s in world.structures:
		if pc.pos == null or not Poison.taintable(defs, s) or not Fire.touches(defs, s, pc.pos):
			continue
		var sid: int = s.id
		var why2: String = Poison.taint_refusal(world, defs, pc, s)
		sheet.next_icon = Pictures.of(defs, "structure:" + String(s.type))
		sheet.action("Poison the %s" % String(defs.get_def("structures", s.type).label).to_lower(),
				why2 if why2 != "" else "For two days whoever eats or drinks from it may fall ill.", why2 == "", func(): _open_taint(sid))
		n += 1 if why2 == "" else 0
	return n


## The second tap before poisoning a store or a well: who might see, what it will cost.
func _open_taint(sid: int) -> void:
	var pc := world.pc_entity()
	var s = null
	for st in world.structures:
		if int(st.id) == sid:
			s = st
	if s == null:
		return
	var place := String(world.map.place_at(Vector2i(s.pos[0], s.pos[1])).get("id", ""))
	sheet.open("Poison the %s?" % String(defs.get_def("structures", s.type).label).to_lower())
	sheet.note("Everyone who lives here may fall ill over the next two days%s. It rarely kills, but someone already weak could die." % (", you too" if place != "" and place == Places.home_id(world, pc) else ""), Palette.TEXT)
	if place != "":
		var w := Theft.watchers(world, place, pc.pos, pc.id)
		if not (w[0] as Array).is_empty():
			sheet.note("%s would see you. They'd hate you for it, and the whole household with them." % Work.list_words(w[0].map(func(m): return m.name)), Palette.DANGER)
		elif not (w[1] as Array).is_empty():
			sheet.note("Nobody would see, but %s knows you're about: when they fall ill, they'll suspect you." % Work.list_words(w[1].map(func(m): return m.name)), Palette.HEARTH)
	sheet.nav("Leave it", "", true, _open_do)
	var deed := sheet.action("Poison it", "", true, func():
		_command({"type": "taint", "structure": sid})
		_open_do())
	Sheet.tint(deed, Palette.DANGER)
	sheet.fit()


# --- 0.59: services (sim/systems/services.gd) ------------------------------------------------------

## The Talk sheet's rows: offering your services to their village, and handing over what you
## promised it.
func _service_rows(who, near: bool) -> void:
	var pc := world.pc_entity()
	var pl: Dictionary = pc.ai.get("pledge", {})
	var who_id: int = who.id
	if pl.has("svc") and String(pl.get("task", "")) in ["bring", "forge"] and Places.home_id(world, who) == String(pl.get("place", "")):
		var have: Array = Services.handable(defs, pc)
		var h_why: String = Services.hand_refusal(world, defs, pc, who)
		if h_why == "" and not near:
			h_why = "Walk over first."
		var what := ", ".join(have.map(func(r): return "%d %s" % [int(r[1]), String(defs.get_def("items", String(r[0])).get("label", r[0])).to_lower()]))
		sheet.action("Hand over what you promised", h_why if h_why != "" else "%s, toward %d of %d." % [what, int(pl.done), int(pl.want)], h_why == "", func():
			if _command({"type": "serve_hand", "of": who_id}):
				hud.toast("Handed over to %s." % EventText._name(world, who_id), Palette.GOOD, 3.0)
			_open_talk(world.entities[who_id]))
	var pid := Places.home_id(world, who)
	if pid == "" or not world.place_ids.has(pid) or Places.is_group_home(pid) or pid == Places.home_id(world, pc) or who.ai.has("trader") or who.hostile:
		return   # (nobody's village to speak for, or your own: no row)
	var why: String = Services.offer_refusal(world, defs, pc, who)
	sheet.nav("Offer your services", why if why != "" else "As a healer, hunter, builder, smith, or caster: %s says what %s needs now." % [who.name, Places.mid(world, pid)], why == "", func(): _open_services(who_id))


## What their village needs, and what you could offer it.
func _open_services(who_id: int) -> void:
	var who = world.entities.get(who_id)
	if who == null or not who.alive:
		return
	var pc := world.pc_entity()
	var pid := Places.home_id(world, who)
	sheet.open("Offer your services · %s" % Places.label(world, pid))
	var near: bool = pc.pos != null and who.pos != null and (who.pos - pc.pos).length() <= 1.5
	var ns: Array = Services.needs(world, defs, pid, pc)
	sheet.note("%s says what %s needs now. Kept, they think the better of you, the more it mattered; now and then they press something on you from what they can spare. Given and not kept, they think less of you." % [who.name, Places.mid(world, pid)], Palette.MUTED)
	for kind in Services.KINDS:
		sheet.heading(_cap(kind))
		var sk: String = Services.skill_refusal(defs, pc, kind)
		var mine: Array = ns.filter(func(n): return String(n.kind) == kind)
		if mine.is_empty():
			sheet.note(Services.nothing_words(world, kind, pid), Palette.MUTED)
			continue
		for n in mine:
			var why: String = sk if sk != "" else Services._meet_refusal(world, defs, pc, n, defs.config.services)
			if why == "":
				why = Services.offer_refusal(world, defs, pc, who)
			if why == "" and not near:
				why = "Walk over first."
			var hours: int = int(defs.config.services.get("hours_" + kind, 24))
			var task: String = String(n.task)
			var nwho: int = int(n.get("who", -1))
			var said: String = Services.need_words(world, defs, n)
			var sub: String = why if why != "" else "Within %s. %s" % ["a day" if hours <= 24 else "%d days" % (hours / 24), Services.pay_words(world, defs, n, who)]
			sheet.action(said, sub, why == "", func():
				if _command({"type": "offer_service", "of": who_id, "kind": kind, "task": task, "for": nwho}):   # 0.60: "for", not "who" (that is who acts: "no such person")
					hud.toast("You've given %s your word: %s." % [Places.mid(world, pid), said.to_lower()], Palette.GOOD, 5.0)
					sheet.close()
				else:
					_open_services(who_id))
	sheet.fit()



# --- 0.79 Here Be Dragons: going on to the next map (sim/systems/atlas.gd) --------------------------

## The pad pushing off the map's edge (on a world of maps): the step isn't taken; going on is asked
## (or, at the world's end, said). True when the press was the edge's.
func _edge_cross(dir: Vector2i) -> bool:
	var pc := world.pc_entity()
	if dir == Vector2i.ZERO or pc.pos == null or not Atlas.on(world) or _in_arena() or not _cross.is_empty():
		return false
	var off := Atlas.off_edge(world, pc.pos, dir)
	if off == Vector2i.ZERO:
		return false
	_hold_world()
	_pad_held = false
	_pad_dir = Vector2i.ZERO
	_finishing_step = false
	if pc.action != null and pc.action.type == "walk" and pc.action.has("dir"):
		pc.action = null
	_stop_time()
	_ask_cross(off)
	return true


## 0.84 (boats): the way off the map's edge a boat at it stopped facing (its facing first, then any
## edge it lies on), or zero when it isn't at one or there's no world beyond (one map).
func _boat_edge(pc) -> Vector2i:
	if pc.pos == null or not Atlas.on(world) or not Rafts.at_helm(pc):
		return Vector2i.ZERO
	var f := Rafts.face_of(pc.ai.raft)
	var off := Atlas.off_edge(world, pc.pos, f)
	if off != Vector2i.ZERO:
		return off
	for d in [Atlas.EAST, Atlas.WEST, Atlas.NORTH, Atlas.SOUTH]:
		off = Atlas.off_edge(world, pc.pos, d)
		if off != Vector2i.ZERO:
			return off
	return Vector2i.ZERO


## Go on? The land beyond, who comes, what stays. At the world's end, or in a fight, it says why not.
func _ask_cross(dir: Vector2i) -> void:
	var why := Atlas.crossing_refusal(world, defs, dir)
	if why != "":
		hud.toast(why, Palette.TEXT, 3.0)
		return
	var to := Atlas.neighbour(world.atlas, String(world.cell), dir)
	var land := Atlas.map_name(world.atlas, to)
	var pc := world.pc_entity()
	var party: Array = Atlas.party(world, defs, pc).filter(func(id): return id != pc.id and world.entities[id].kind != "group")
	var names: Array = party.map(func(id): return world.entities[id].name)
	var first := not Atlas.built(world.atlas, to)
	var body := ("Beyond the edge lies %s. You have never been that way: the land is made as you arrive, a minute or two's wait, once." % land) if first \
			else ("Beyond the edge lies %s. You have been there before; what happened since is lived through as you arrive." % land)
	if Rafts.at_helm(pc):   # 0.84 (boats)
		body += "\n\nThe %s goes on with you, its hold too, onto the nearest water there." % Rafts.word(defs, pc.ai.raft)
	body += "\n\n" + (("With you: %s." % _and_list(names)) if not names.is_empty() else "You go alone.")
	body += " Everyone else stays here, and this land stands still until you come back."
	if Atlas.home_key(world) == String(world.cell):
		body += " Home stays home."
	_confirm("Go on %s?" % Atlas.dir_words(dir), body, "Go on", func(): _start_cross(dir))


## The crossing, on a worker: the loading screen shows its progress; nothing on the screen touches
## the world until it is done (`_cross_tick`).
func _start_cross(dir: Vector2i) -> void:
	_finish_step()
	_stop_time()
	sheet.close()
	minimap.hide()
	_save_now()   # (the map as it stands, then the crossing: killed half way, the game comes back here)
	store.flush()
	var pc := world.pc_entity()
	var to := Atlas.neighbour(world.atlas, String(world.cell), dir)
	var n: int = Atlas.party(world, defs, pc).filter(func(id): return id != pc.id and world.entities[id].kind != "group").size()
	crossing_screen.grid.defs = defs   # 1.2 (crossing_map_terrain; the designer: "shows the world map's cells empty"): the lands been to drawn in their ground
	crossing_screen.begin(world.atlas, String(world.cell), to, Atlas.home_key(world), Atlas.dir_words(dir), not Atlas.built(world.atlas, to), n, Atlas.lived_words(defs))
	map_view.visible = false
	map_view.process_mode = Node.PROCESS_MODE_DISABLED
	_cross_said = ["freeze", 0, 1]
	_cross_result = {}
	_cross = {"dir": dir, "from": String(world.cell), "to": to}
	_cross.task = WorkerThreadPool.add_task(_cross_work.bind(dir, world), false, "go to the next map")


func _cross_work(dir: Vector2i, w) -> void:
	var r := Atlas.cross(store, w, defs, dir, version, func(stage: String, done: int, total: int):
		_cross_lock.lock()
		_cross_said = [stage, done, total]
		_cross_lock.unlock(), func(lw, d): return LandsDigest.make(lw, d))   # 0.84: the land left kept in words for the reading screens
	_cross_lock.lock()
	_cross_result = r
	_cross_lock.unlock()


func _cross_tick() -> void:
	_cross_lock.lock()
	var said: Array = _cross_said.duplicate()
	_cross_lock.unlock()
	if _cross.has("pick"):
		return   # 0.94: the new land made, its village being picked (nothing saved until one is)
	crossing_screen.progress(String(said[0]), int(said[1]), int(said[2]))
	if not WorkerThreadPool.is_task_completed(int(_cross.task)):
		return
	WorkerThreadPool.wait_for_task_completion(int(_cross.task))
	var r := _cross_result
	var to := String(_cross.to)
	var began_new: bool = _cross.has("new")
	if began_new and r.get("world") != null:   # 0.94: a newcomer on a new land: its village picked first
		_cross = {"to": to, "new": String(_cross.new), "pick": r}
		_open_new_land_picker()
		return
	_cross = {}
	map_view.process_mode = Node.PROCESS_MODE_INHERIT
	map_view.visible = true
	if began_new:
		crossing_screen.hide()
		_new_land_done(r, to)
		return
	if r.get("world") == null:
		crossing_screen.hide()
		hud.toast("You can't go on: %s." % String(r.get("error", "")), Palette.TEXT, 4.0)
		return
	_replace_world(r.world)
	_save_now()   # (the atlas, then this map: the crossing's commit)
	crossing_screen.hide()
	var land := Atlas.map_name(world.atlas, to)
	if bool(r.get("built", false)):
		hud.toast("You come into %s for the first time." % land, Palette.HEARTH, 4.0)
	else:
		hud.toast("You come into %s." % land, Palette.TEXT, 3.0)
	if int(r.get("since", -1)) >= 0 and int(r.get("days", 0)) >= 1:
		_show_away_card(int(r.since), "Home again" if Atlas.home_key(world) == to else "Back in %s" % land)


## Talk → Band: Leave band, asked first: they go back to the homestead without you.
func _ask_leave_band() -> void:
	var going := Atlas.band_from_away(world)
	if going.is_empty():
		return
	var names: Array = going.map(func(e): return e.name)
	_confirm("Leave band?", "%s will go back without you: each to their own home, on their own map. You'll find them there when you next go." % _and_list(names),
		"Leave band", func():
			_hold_world()
			var why := Atlas.send_home(world, defs)
			if why != "":
				hud.toast(why, Palette.TEXT, 3.0)
				return
			dirty = true
			_save_now()
			hud.toast("%s set off for home." % _and_list(names), Palette.TEXT, 3.0)
			_open_band())


## Menu → Leave home (on a world of maps): no home anywhere; asked first.
func _ask_leave_home() -> void:
	var pc := world.pc_entity()
	var home := Places.home_id(world, pc)
	var where := Places.label(world, home) if home != "" else Atlas.map_name(world.atlas, String(world.atlas.get("home", "")))
	_confirm("Leave home?", "%s is no longer your home: you wander, and any village that will have you can be home again (Talk → Ask to live at). Your housemates stay." % _cap(where),
		"Leave home", func():
			_hold_world()
			var why := Atlas.leave_home(world, defs)
			if why != "":
				hud.toast(why, Palette.TEXT, 3.0)
				return
			dirty = true
			_save_now()
			hud.toast("You have left home.", Palette.TEXT, 3.0))
