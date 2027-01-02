extends RefCounted
## 0.84 (dream): the tutorial dream (the designer's 0.84 spec: "tutorial dream (cosy, can't die)").
## 0.99 (npe_three_isles; the designer, 2026-12-22: "it needs to teach the player how to use all the
## skills they come with, and the basic game mechanics... Second - it needs to showcase the depth of
## the game... Maybe we have the player move between different islands for different stages of the
## NPE and sleep in between"): three nights, an isle each, slept between.
##  1. The Shore (needs), alone in the woods at first (1.6): walk, gather (the work runs by itself), eat, drink from
##     the stream, draw water to carry (1.7, npe_drink_then_draw), a need's card (needs
##     come first), a campfire laid out and then worked on (Do, Here), a first hunt (1.6, dream_first_hunt;
##     the designer: "maybe craft a sling, shoot a rabbit, cook the meat, eat the meat, make a fur hood.
##     don't carry any of that over to the real world"; 1.7, npe_second_rabbit: two rabbits more for the hood, each
##     with its pelt, and a look in the pack at what is worn); then up the path to a village, for a chat (belonging)
##     and a night's sleep.
##  (the apprenticeship is chosen here, on the real character: view/dream_view.gd, apprentice_card.gd)
##  2. The Hearth (people): a small village of kind, unhurried folk. A good turn
##     (a favour or a gift: being thought well of), an answer to someone who comes to ask (a lesson
##     offered), a short lesson (about two hours, or four practice games: npe_short_lesson), what you
##     live for (the first step of a path; 1.7, npe_purpose_once: not if it was chosen when they were made), a try of
##     each skill the first night didn't teach (1.7, npe_no_second_forage), the
##     apprenticeship's among them, each with a plain prompt; then sleep.
##  3. The Vision (watch only): short scenes built on demand (sim/systems/vision.gd).
## Each night is a World of its own, made here and never saved (Store refuses a world whose
## `dreaming` is set, as it does an Arena's), swapped in by the screen while the real world waits,
## put aside whole and untouched. Waking (the last of it, or "Wake up" at any time) carries nothing
## back (0.99: the apprenticeship, chosen between the first night and the second, is what a new
## character starts with).
##
## No teeth: no need falls below FLOOR (Needs.tick), nobody can die (Needs.die refuses), nobody
## falls ill (Disease.fall_ill refuses), and the hour's trouble is not run (Sim._phase's
## DREAM_STILL: no wild beasts spawned, no raids, bands, trips, traders, petitions, pacts, asks).
## No far places (an empty `far`, so Far.ensure makes none), no gates, no herds. 0.99 (npe_isle_pace:
## "The isle's villagers sprint about. Make them slower, or have more of them taking it easy more
## often"): the isles' folk walk at FOLK_PACE (Peoples.walk_mult, while dreaming) and most of them
## are easygoing (the `lazy` trait: idling outbids the lesser chores).
##
## The steps advance when the sim sees the act FINISHED (1.7, npe_steps_wait; the designer: "at the moment
## the steps move on as soon as the action is started (e.g. setting the snare)"): `saw` from World.record
## (only while dreaming: one emptiness test on every other world's events), `worked` from Work.tick as a
## round of work ends (the works that record no event of their own: a snare, a drill, a sowing), and the
## rest from `minute` (Sim phase 5, only while dreaming) and `look` (that, and the screen's banner): the
## walk, a lesson's time. Acts may be done in any order; the banner shows the first not yet done.
## What a step asks for on the ground has a flag and an arrow to it (1.7, npe_arrow_to_things: `spot`,
## one of Flags.asked while dreaming).
## State: world.dreaming {night, seen: {step id: time}, from: [x, y] (where the walk is counted
## from), real_pc: the real character's id, skills: the skills the night began with, craft, tries:
## [skill ids], lesson: {min, rounds}, asker: an id once someone sets out to ask, rabbits: how many
## they've brought down, aimed: 1 if what they live for was chosen before the dream, at: [step id, x, y],
## the tile the step's flag stands on}.

const Lazy := preload("res://sim/core/lazy.gd")
const Clock := preload("res://sim/core/clock.gd")
const World := preload("res://sim/state/world.gd")
const Explore := preload("res://sim/systems/explore.gd")
const Inventory := preload("res://sim/systems/inventory.gd")

const FLOOR := 55.0          # no need goes below this in a dream: the first stage at worst (hungry, thirsty, tired, chilled)
const WALK_TILES := 3        # tiles from the start that count as having walked
const START_NEEDS := {"food": 62.0, "water": 56.0, "rest": 82.0}   # hungry and thirsty enough to eat and drink, tired enough to sleep by evening
const GIFTS := [{"item": "thatch", "qty": 4}, {"item": "poles", "qty": 2}]   # enough to make a first thing with
const RABBITS := 3           # 1.7 (npe_second_rabbit): the rabbits hunted for a fur hood, a pelt each, every time
const PELT := "rabbit_pelt"
const HOOD := "fur_hood"
const CRAFTS := ["twist_reed_rope", "make_torches", "make_club", "make_sling"]   # the first known (else taught here) is the one suggested (1.6: a sling is the first night's)
const HUNT_FOOD := 60.0      # 1.6: hungry enough, once the meat is cooked, to eat it
const RABBIT_NEAR := 8       # 1.6: a rabbit within this of the dreamer, while they have one to shoot (one that gets away is let go)
const RABBIT_OFF := 5        # ...brought on to the grass this far off: in a sling's reach, on a phone's screen, and past where it startles
const RABBIT_OUT := 14       # ...or, with no open ground there, out to this
const PLACE_NAME := "Driftholm"
const HEARTH_NAME := "Emberwick"
const SEED_SALT := 84084
const FOLK_PACE := 0.5       # 0.99 (npe_isle_pace): the isles' folk walk at half the pace
const LESSON_MINUTES := 120  # 0.99 (npe_short_lesson): a lesson in the dream is about two hours...
const LESSON_ROUNDS := 4     # ...or four practice games
const TRY_GAIN := 0.004      # a skill raised by this much, and nothing still under way, has been tried
const ASK_NEAR := 2          # the one who comes to ask makes their offer from this near
const NIGHTS := ["shore", "hearth", "vision"]

## The first night's steps, in the order the banner offers them. `target` names the HUD control to
## outline (hud.gd `tutor`). 0.99 (npe_wait_auto: the work starts by itself, there's no Wait to tap;
## npe_campfire_step: "walk up to the campfire you placed, then Do, Here, work on it").
const SHORE_STEPS := [
	# 0.99.1 (the designer, NPE notes: Wake up beside the words squashed them; "make waking up the
	# first help note"): the way out is the Menu's, and the first thing said
	{"id": "wake", "target": "menu", "words": "This is a dream. Wake up whenever you like: tap Menu, then Wake up.", "button": "Got it"},
	{"id": "walk", "target": "pad", "words": "Hold the pad to walk. Take a few steps."},
	{"id": "gather", "target": "do", "words": "Food first. Follow the arrow to the flag at the berry bushes, tap Do, and gather some. The work starts by itself."},
	{"id": "eat", "target": "eat", "words": "You're hungry. Tap Eat."},
	# 1.6 (dream_draw_water), 1.7 (npe_drink_then_draw; the designer: "Rather than draw water then drink in the
	# tutorial dream, make it drink from the stream then draw water for later, so we teach them both")
	{"id": "drink", "target": "drink", "words": "And thirsty. Walk to the flag at the stream, and tap Drink."},
	{"id": "draw", "target": "do", "words": "Now some to carry, for later. Still beside the stream: Do, then Here, then Draw water."},
	{"id": "need", "target": "needs", "words": "Your needs come first. Tap one at the top to see what's behind it."},
	{"id": "campfire", "target": "do", "words": "Build a campfire: Do, then Build, then Campfire, and tap where it goes. Then walk up to it, and Do, then Here, then work on it."},
	# 1.6 (dream_first_hunt): a first hunt, from the sling to the hood
	{"id": "thatch", "target": "do", "words": "Now a hunt, and for that you need a sling. Go to the flag in the reeds and cut some thatch: Do, then Here, then Cut thatch."},
	{"id": "sling", "target": "do", "words": "Twist it into a sling: Do, then Craft, then Craft sling."},
	{"id": "rabbit", "target": "", "words": "%s Stand still, tap it, and choose Hunt."},
	# 1.7 (npe_meat_in_pack; the designer: "mention the meat is already in your pack otherwise they'll assume they have to loot the corpse")
	{"id": "cook", "target": "do", "words": "That's dinner: the meat is already in your pack. Stand by your campfire and cook it: Do, then Craft, then Cook meat."},
	{"id": "meal", "target": "eat", "words": "Hunting is hungry work. Tap Eat."},
	# 1.7 (npe_second_rabbit; the designer: "Get them to hunt the second rabbit for the fur pelt hood bit",
	# and, a hood taking three pelts, "or there could be three dream rabbit?")
	{"id": "pelts", "target": "", "words": "Its pelt is in your pack too. Three make a warm hood. %s Tap it, and choose Hunt.", "count": PELT},
	{"id": "hood", "target": "do", "words": "Three pelts, enough for a hood: Do, then Craft, then Sew fur hood."},
	# 1.7 (npe_hood_worn; the designer: "the hood auto equipped because you weren't wearing anything better,
	# go into pack and expand the equipped group to see what you're wearing")
	{"id": "worn", "target": "pack", "words": "%sOpen Pack & Storage, and tap Equipped to see what you're wearing."},
	# 1.6 (dream_woods_first; the designer: "you've met your food and drink needs, you have needs to
	# belong and to rest. let's find a village")
	{"id": "village", "target": "", "words": "You've met your needs for food and drink. You need to belong, and to rest, too. Let's find a village: follow the arrow up the path, north through the trees."},
	{"id": "talk", "target": "talk", "words": "People are a need too. Go up to someone, tap Talk, and choose Chat."},
	{"id": "sleep", "target": "rest", "words": "Night is coming. Move inside one of the huts, then tap Rest and sleep."},
]
## The second night's (the tries and the sleep are added after them: `steps`).
const HEARTH_STEPS := [
	{"id": "kindness", "target": "talk", "words": "Being thought well of is a need too. Do someone a good turn: Talk, then give them something they need, or a gift."},
	{"id": "answer", "target": "", "words": "%s is coming over to ask you something. Answer them."},
	{"id": "lesson", "target": "", "words": "%s"},
	{"id": "aim", "target": "", "words": "Choose what you live for: having a purpose, and getting closer to it, is a need too.", "button": "Choose"},
]
const HEARTH_SLEEP := {"id": "sleep", "target": "rest", "words": "That's the village. Tap Rest and sleep: one more dream to come."}
## Kept for the 0.84 checks: the first night's steps.
const STEPS := SHORE_STEPS

## How to try each skill on the Hearth isle (npe_teach_basics: "a try of each skill the character
## starts with... with a concrete prompt for how to use it"). The isle has what each wants.
const TRY_WORDS := {
	"foraging": "You know foraging: pick berries at the thicket in the north-east, or dig roots on the meadow.",
	# 1.7 (npe_pottage; the designer: "get them to cook a compound meal like pottage, they already cooked meat")
	"cooking": "You know cooking, and a proper meal takes several things. By the fire, Do, then Craft, then Cook pottage: cabbage, onion, carrots, and water, all in your pack.",
	"construction": "You know building: raise a standing torch with the poles and thatch you carry. Do, then Build, then Standing torch, and tap where it goes. Then Do, then Here, beside it.",
	"crafting": "You know crafting: make %s. Do, then Craft.",
	"hunting": "You know hunting: set the snare you carry in the wood to the west. Do, then Here, among the trees.",
	"melee": "You know melee: drill at the training yard on the east side of the village. Walk up to it, then Do, then Here.",
	"ranged": "You know ranged: shoot at the butts on the east side with the sling you carry. Walk up to them, then Do, then Here.",
	"social": "You know how to talk people round: chat with someone, and do them a good turn.",
	"medicine": "You know medicine: by the fire, make a woundwort poultice from the woundwort you carry. Do, then Craft.",
	"magic": "You know magic: cast a spell you know. Do, then Cast.",
	"smithing": "You know smithing: at the forge on the west side, forge a knife from the iron you carry. Do, then Craft.",
	"calligraphy": "You know calligraphy: map the land about here on the paper you carry. Do, then Craft.",
	"farming": "You know farming: sow the field south-west of the village with the seed you carry. Walk onto it, then Do, then Here.",
	"animal_handling": "You know animal handling: see to the goat in the pen east of the village. Walk up to it, then Do, then Here.",
	"oaksinging": "You know Oaksinging: sing the felled stump at the wood's edge, west of the huts, green again. Stand beside it, then Do, then Here.",
	"dark_art": "You know the hollow art: cast a spell and draw its price from someone beside you. Do, then Cast.",
}
const TRY_WORDS_ANY := "You know %s: try it."
## What each try puts in the pack, if anything.
const TRY_KIT := {
	"cooking": [{"item": "cabbage", "qty": 1}, {"item": "onion", "qty": 1}, {"item": "carrot", "qty": 2}, {"item": "water", "qty": 1}],   # 1.7: a pottage's
	"construction": [{"item": "poles", "qty": 1}, {"item": "thatch", "qty": 2}],   # 1.6: raising something (cutting poles is Forestry now)
	"hunting": [{"item": "snare", "qty": 1}],   # 1.6: (fishing is its own skill)
	"ranged": [{"item": "sling", "qty": 1}],
	"medicine": [{"item": "woundwort", "qty": 3}, {"item": "water", "qty": 2}],
	"smithing": [{"item": "iron", "qty": 1}],
	"calligraphy": [{"item": "paper", "qty": 1}, {"item": "ink", "qty": 1}],
	"farming": [{"item": "barley_seed", "qty": 6}],
}
## 1.7: the work that is the try, where any other with the same skill isn't (meat was cooked the night before).
const TRY_DOES := {"cooking": "cook_pottage"}
## 1.7 (npe_no_second_forage; the designer: "you get taught to forage but you've already done that on day 1"):
## what the first night teaches, left out of the second. Hunting is tried only by its own apprentice, who
## sets a snare: the first night hunts with a sling.
const TAUGHT_FIRST := ["foraging", "hunting"]
## 1.7: what the first night's steps use up, made good if it was lost or spent on something else.
const SHORE_KIT := {"sling": [{"item": "thatch", "qty": 2}], "rabbit": [{"item": "sling", "qty": 1}], "cook": [{"item": "raw_meat", "qty": 1}],
		"meal": [{"item": "cooked_meat", "qty": 1}], "pelts": [{"item": "sling", "qty": 1}], "hood": [{"item": PELT, "qty": RABBITS}]}
const GIFT_ITEMS := ["torch", "sling", "reed_cape"]   # the first giftable is carried for the good turn
const ART := "dark_art"

## The first isle: 36 x 58, water all round (the stream's tiles: drinkable, not walkable). 1.6
## (dream_woods_first; the designer: "start them in a forested part of the island by themselves, do a
## few things like that, and then walk to the village"): the woods are its south, with a clearing where
## the dreamer starts, berries on its west side, a stream down its east with reeds on its bank, and a path north to the village.
const ROWS := [
	"~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~",
	"~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~",
	"~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~",
	"~~~~~~~~~~~~~........~~~~~~~~~~~~~~~",
	"~~~~~~~~~~~~.............~~~~~~~~~~~",
	"~~~~~~~~TT.T................~~~~~~~~",
	"~~~~~~~.TTTT.................~~~~~~~",
	"~~~~~~~TT.TT..................~~~~~~",
	"~~~~~T.TTTT.....................~~~~",
	"~~~~~TTT.TTT..............b.bbb~~~~~",
	"~~~~~.TTTT.T...............bbb..~~~~",
	"~~~~.........___________..bbb.b..~~~",
	"~~~..........___________..bb.bb...~~",
	"~~~..........___________..b.bbb...~~",
	"~~~..........___________...bbb....~~",
	"~~...........___________..........~~",
	"~~~..........___________.........~~~",
	"~~~..........___________.........~~~",
	"~~~~.........___________.........~~~",
	"~~~~.........___________........~~~~",
	"~~~~..,,,,,,,,.................~~~~~",
	"~~~~..,,,,,,,,................r~~~~~",
	"~~~~~.,,,,,,,,..............rrr~~~~~",
	"~~~~~~~,,,,,,,..............r~~~~~~~",
	"~~~~~~~,,,,,,,..............rr~~~~~~",
	"~~~~~~~T...T...T...T...T...T.~~~~~~~",
	"~~~~~~~......TTT...........TTT~~~~~~",
	"~~~~~~.T....T....T....T..T.T..T~~~~~",
	"~~~~~~TTTTTTTTT...TTTTTTTTTTTTT~~~~~",
	"~~~~TTTTTTTTTTTT...TTTTTTTTTTTTT~~~~",
	"~~~~TTTTTTTTTTTTT...TTTTTTTTTTT~~~~~",
	"~~~~TTTTTTTTTTTTT...TTTTTTTTTTTTT~~~",
	"~~~~TTTTTTTTTTTTTT...TTTTT~TTTTT~~~~",
	"~~~~TTTTTTTTT.T,.T...TTTT~~TTTTT~~~~",
	"~~~~~TTTT.TT.,,,,....TT.T~TTTTT~~~~~",
	"~~~~TTTTTT,,,,,,,,,,,,,.~~TTTTTT~~~~",
	"~~~~TTT.Tbb,,,,,,,,,,,,,~TTTTTTT~~~~",
	"~~~~TTTT.b,,,,,,,,,,,,,,~.TTTTTT~~~~",
	"~~~~TTT..,b,,,,,,,,,,,r~~TTTTTT~~~~~",
	"~~~~~TTT.b,b,,,,,,,,,rr~TTTTTTT~~~~~",
	"~~~~~TTTT,b,,,,,,,,,,rr~T.TTTT~~~~~~",
	"~~~~~~TTTT,,,,,,,,,,,,r~~TTTTTT~~~~~",
	"~~~~~~~TTT..,,,,,,,,..TT~TTTTT~~~~~~",
	"~~~~~~~~TTT.T.T.T.T.T.TT~~TTT~~~~~~~",
	"~~~~~~~~TTTTTTTTTTTTTTTTT~T~~~~~~~~~",
	"~~~~~~~~~TTTTTTTTTTTTTTTT~~~~~~~~~~~",
	"~~~~~~~~~~~TTTTTTTTTTTTTT~~~~~~~~~~~",
	"~~~~~~~~~~~~~~TTTTTTTT~~~~~~~~~~~~~~",
	"~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~",
	"~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~",
	"~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~",
	"~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~",
	"~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~",
	"~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~",
	"~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~",
	"~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~",
	"~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~",
	"~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~",
]

const FOLK := [
	{"id": "mossa", "name": "Mossa", "age_years": 58, "pos": [16, 16], "bed": [15, 13], "colour": "#7a6a4a",
		"skills": {"foraging": 7, "cooking": 5, "medicine": 3}, "traits": ["caring", "lazy"],
		"kit": [{"item": "peasant_clothes", "qty": 1}, {"item": "water", "qty": 2}, {"item": "berries", "qty": 4}]},
	{"id": "tobin", "name": "Tobin", "age_years": 34, "pos": [19, 16], "bed": [16, 13], "colour": "#5a6e8a",
		"skills": {"construction": 6, "crafting": 6, "hunting": 2}, "traits": ["steady", "curious"],
		"kit": [{"item": "peasant_clothes", "qty": 1}, {"item": "water", "qty": 2}]},
	{"id": "elva", "name": "Elva", "age_years": 27, "pos": [17, 18], "bed": [21, 13], "colour": "#8a5a6e",
		"skills": {"foraging": 4, "crafting": 4, "animal_handling": 2}, "traits": ["caring", "lazy"],
		"kit": [{"item": "peasant_clothes", "qty": 1}, {"item": "water", "qty": 2}, {"item": "berries", "qty": 3}]},
	{"id": "pell", "name": "Pell", "age_years": 41, "pos": [20, 17], "bed": [22, 13], "colour": "#6e7a4a",
		"skills": {"construction": 4, "social": 5, "cooking": 3}, "traits": ["steady", "lazy"],
		"kit": [{"item": "peasant_clothes", "qty": 1}, {"item": "water", "qty": 2}]},
]
const REGARD := 60   # what the isles' folk and the dreamer think of each other

## The second isle, the Hearth: 34 x 32 (open water to the south, so the view at the foot of the
## village isn't the map's black edge). A village (huts, a fire, the forge, the training yard and
## butts), a wood west (a felled stump at its edge), berry thickets north-east, a meadow south-west
## (and a field), reeds on the south-east shore, a pen east.
const HEARTH_ROWS := [
	"~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~",
	"~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~",
	"~~~~~~~~~~~~~~~~~~.~~~~~~~~~~~~~~~",
	"~~~~~~~~~~~.~...~...~..~~~~~~~~~~~",
	"~~~~~~~~~~T............~.~~~~~~~~~",
	"~~~~~~~~TT...............~~~~~~~~~",
	"~~~~~~~~TTT..............b.b~~~~~~",
	"~~~~~TT.TTT..............bb.b~~~~~",
	"~~~~~TTT.TT..............bbb.~~~~~",
	"~~~T.TTTT.T______________.bbb.~~~~",
	"~~~TT.TTTT.______________.....~~~~",
	"~~~TTT.TTTT______________......~~~",
	"~~.........______________.....~~~~",
	"~~~........______________.......~~",
	"~~.........______________.......~~",
	"~~~........______________......~~~",
	"~~~........______________......~~~",
	"~~~........______________.....~~~~",
	"~~~,,,,,,,,______________.....~~~~",
	"~~~~~,,,,,,______________..rrr~~~~",
	"~~~~,,,,,,,...............rrr~~~~~",
	"~~~~~,,,,,,..............rrrr~~~~~",
	"~~~~~~~,,,,..............rr~~~~~~~",
	"~~~~~~~,,,,..............rr~~~~~~~",
	"~~~~~~~~~~,............~~~~~~~~~~~",
	"~~~~~~~~~~~~~......~..~~~~~~~~~~~~",
	"~~~~~~~~~~~~~~~~~.~~~~~~~~~~~~~~~~",
	"~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~",
	"~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~",
	"~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~",
	"~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~",
	"~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~",
]
const HEARTH_STUMP := [10, 9]   # forest at the wood's edge, felled (for an Oaksinging try)
const HEARTH_FOLK := [
	{"id": "brisa", "name": "Brisa", "age_years": 56, "pos": [16, 14], "bed": [13, 11], "colour": "#7a5a3a",
		"skills": {"foraging": 7, "cooking": 6, "medicine": 4, "hunting": 3}, "traits": ["caring", "lazy"],
		"kit": [{"item": "peasant_clothes", "qty": 1}, {"item": "water", "qty": 2}, {"item": "berries", "qty": 3}]},
	{"id": "corran", "name": "Corran", "age_years": 40, "pos": [14, 17], "bed": [14, 11], "colour": "#5a5a7a",
		"skills": {"construction": 6, "smithing": 4, "melee": 5, "crafting": 3}, "traits": ["steady", "lazy"],
		"kit": [{"item": "peasant_clothes", "qty": 1}, {"item": "water", "qty": 2}]},
	{"id": "wenna", "name": "Wenna", "age_years": 29, "pos": [20, 16], "bed": [17, 11], "colour": "#4a7a5a",
		"skills": {"hunting": 6, "ranged": 5, "crafting": 5, "foraging": 3}, "traits": ["curious", "bold"],
		"kit": [{"item": "peasant_clothes", "qty": 1}, {"item": "water", "qty": 2}]},
	{"id": "odo", "name": "Odo", "age_years": 51, "pos": [18, 18], "bed": [18, 11], "colour": "#7a6e4a",
		"skills": {"farming": 6, "animal_handling": 6, "social": 4, "cooking": 3}, "traits": ["caring", "lazy"],
		"kit": [{"item": "peasant_clothes", "qty": 1}, {"item": "water", "qty": 2}]},
	{"id": "lark", "name": "Lark", "age_years": 23, "pos": [21, 13], "bed": [21, 11], "colour": "#8a4a6a",
		"skills": {"social": 6, "crafting": 4, "calligraphy": 3, "foraging": 4}, "traits": ["curious", "lazy"],
		"kit": [{"item": "peasant_clothes", "qty": 1}, {"item": "water", "qty": 2}]},
]


# --- making it ---------------------------------------------------------------------------------

## The first isle's map as a World's `src` ({meta, rows}), with its place, huts, folk, bonds and stores.
static func island() -> Dictionary:
	var stock := [{"item": "dried_berries", "qty": 30}, {"item": "roots", "qty": 12}, {"item": "firewood", "qty": 16},
			{"item": "water", "qty": 10}, {"item": "thatch", "qty": 6}, {"item": "poles", "qty": 4}]
	return _src("dream_isle", "The dreaming isle", ROWS, [16, 38], PLACE_NAME, [13, 11, 11, 9], FOLK,
			[{"type": "hut", "pos": [14, 12]}, {"type": "hut", "pos": [20, 12]}],
			[{"at": [14, 12], "items": stock}, {"at": [20, 12], "items": stock}])


## 0.99 (npe_three_isles): the second isle's map, the Hearth.
static func hearth_isle() -> Dictionary:
	var stock := [{"item": "dried_berries", "qty": 30}, {"item": "roots", "qty": 12}, {"item": "firewood", "qty": 20},
			{"item": "water", "qty": 10}, {"item": "thatch", "qty": 8}, {"item": "poles", "qty": 6}, {"item": "charcoal", "qty": 4}]
	var structures := [{"type": "hut", "pos": [12, 10]}, {"type": "hut", "pos": [16, 10]}, {"type": "hut", "pos": [20, 10]},
			{"type": "campfire", "pos": [17, 15]}, {"type": "forge", "pos": [12, 15]}, {"type": "training_yard", "pos": [22, 14]},
			{"type": "archery_butts", "pos": [22, 18]}, {"type": "pen", "pos": [26, 12]}, {"type": "field", "pos": [6, 19]}]
	return _src("dream_hearth", "The Hearth", HEARTH_ROWS, [17, 17], HEARTH_NAME, [11, 9, 14, 11], HEARTH_FOLK, structures,
			[{"at": [12, 10], "items": stock}, {"at": [16, 10], "items": stock}])


static func _src(id: String, label: String, rows: Array, spawn: Array, place: String, area: Array, folk: Array, structures: Array, stores: Array) -> Dictionary:
	var people := []
	var bonds := []
	var opinions := []
	for f in folk:
		people.append((f as Dictionary).duplicate(true))
		bonds.append({"type": "home", "a": f.id, "b": "homestead"})
		bonds.append({"type": "friend", "a": f.id, "b": "pc"})
		opinions.append({"from": f.id, "to": "pc", "value": REGARD})
		opinions.append({"from": "pc", "to": f.id, "value": REGARD})
	for i in folk.size():
		for j in folk.size():
			if i != j:
				opinions.append({"from": folk[i].id, "to": folk[j].id, "value": 50})
	var meta := {"id": id, "label": label, "size": [rows[0].length(), rows.size()], "spawn": spawn,
			"places": [{"id": "homestead", "label": place, "area": area}],
			"structures": structures, "people": people, "bonds": bonds, "opinions": opinions, "stores": stores, "gates": []}
	return {"meta": meta, "rows": PackedStringArray(rows)}


## The dream for the real world's character: a World founded on the night's isle with the dreamer as
## the real character is (name, people, look, age, attributes, skills; 0.99: and their spells, the
## recipes and plans they know, and the apprenticeship taken), hungry, thirsty and a little tired on
## the first night, a few things in the pack. Reads the real world only: draws nothing from its rng
## and writes nothing to it. `night`: "shore" or "hearth" (the Vision's scenes: Vision.build).
static func build(defs, real, utc: String, night := "shore") -> World:
	var real_pc = real.pc_entity()
	var look: Dictionary = real_pc.ai.get("look", {})
	var pc_opts := {"name": String(real_pc.name), "people": String(real_pc.people)}
	if look.has("tunic"):
		pc_opts["colour"] = String(look.tunic)
	if look.has("hair"):
		pc_opts["hair"] = String(look.hair)
	if look.has("skin"):
		pc_opts["skin"] = int(look.skin)
	if look.has("eyes"):   # 0.99 (npe_eye_colour): the dreamer's eyes too
		pc_opts["eyes"] = String(look.eyes)
	var hearth := night == "hearth"
	var w := World.new()
	w._defs = defs
	w.far = {"v": 1, "founded": 0, "places": [], "trader": {}, "due": {}}   # (Far.ensure: nothing beyond the water)
	w.found(defs, int(hash([String(real_pc.name), int(real_pc.id), SEED_SALT, night]) & 0x7fffffff) if hearth else int(hash([String(real_pc.name), int(real_pc.id), SEED_SALT]) & 0x7fffffff),
			utc, true, {"src": hearth_isle() if hearth else island(), "pc": pc_opts, "village_name": HEARTH_NAME if hearth else PLACE_NAME})
	w.far = {"v": 1, "founded": w.time, "places": [], "trader": {}, "due": {}}
	var p = w.pc_entity()
	copy_dreamer(defs, real_pc, p)
	if not hearth:
		p.pos = w.map.spawn   # 1.6: alone in the woods, not at the village they have a bed in
	p.born = w.time - maxi(0, int(real.time) - int(real_pc.born))
	if not hearth:
		for n in START_NEEDS:
			if p.needs.has(n):
				p.needs[n] = float(START_NEEDS[n])
		var had: int = Inventory.count(p.inventory, "water")   # 1.6: they draw their own
		p.inventory = p.inventory.filter(func(st): return String(st.item) != "water")
		w.ledger_change("water", -had)
	if hearth:
		for s in GIFTS:
			_give(w, p, String(s.item), int(s.qty))
	var aim: Dictionary = real_pc.ai.get("aim", {})
	if not aim.is_empty():   # 1.7 (npe_purpose_once): chosen when they were made, or since: theirs in the dream too, and not asked again
		p.ai["aim"] = aim.duplicate(true)
	var Knowledge = Lazy.l("res://sim/systems/knowledge.gd")
	var craft := craft_for(defs, p)
	if craft != "" and not Knowledge.can_make(defs, p, craft):
		Knowledge._add(p, Knowledge.process_key(craft))
	var Places = Lazy.l("res://sim/systems/places.gd")
	w._home_cache = {}
	var bed: Vector2i = Places.free_bed(w, defs, Places.area(w, "homestead"), p)
	if bed.x >= 0:
		p.bed = bed
	# the whole isle in sight from the start (as an Arena's ground)
	var cw := Explore.cells_w(w.map)
	var ch := Explore.cells_h(w.map)
	var seen := PackedByteArray()
	seen.resize(cw * ch)
	seen.fill(255)
	w.entities[w.homestead].ai["seen"] = Explore.encode(seen, cw, ch)
	w.dreaming = {"night": night, "seen": {}, "from": [p.pos.x, p.pos.y], "real_pc": int(real_pc.id), "skills": p.skills.duplicate(), "craft": craft}
	if not aim.is_empty():
		w.dreaming["aimed"] = 1
	if hearth:
		_hearth(w, defs, p)
	return w


## The dreamer as the real character is: what they know and can do, nothing they own.
static func copy_dreamer(defs, real_pc, p) -> void:
	p.attributes = real_pc.attributes.duplicate()
	p.skills = real_pc.skills.duplicate()
	p.hp_max = int(real_pc.hp_max)
	p.hp = p.hp_max
	p.spells = real_pc.spells.duplicate()
	for m in real_pc.modifiers:
		if not p.modifiers.has(m):
			p.modifiers.append((m as Dictionary).duplicate(true))
	var Knowledge = Lazy.l("res://sim/systems/knowledge.gd")
	for slot in [Knowledge.RECIPES, Knowledge.PLANS]:
		var got: Array = (p.ai.get(slot, []) as Array).duplicate()
		for id in real_pc.ai.get(slot, []):
			if not got.has(id):
				got.append(id)
		got.sort()
		if not got.is_empty():
			p.ai[slot] = got
	var Apprentice = Lazy.l("res://sim/systems/apprentice.gd")
	if real_pc.ai.has(Apprentice.KEY):
		p.ai[Apprentice.KEY] = real_pc.ai[Apprentice.KEY]
	p.ai.erase(Apprentice.DUE)
	p.ai.erase("aim")   # (1.7: `build` gives them the real one's, if it was chosen)


static func _give(w, p, item: String, qty: int) -> void:
	if qty <= 0 or not w._defs.has("items", item):
		return
	p.inventory.append({"item": item, "qty": qty, "spoil": 0.0})
	w.ledger_change(item, qty)


## The Hearth's own: the skills to try and what each wants in the pack, a gift to give, the felled
## stump, a kept goat, the forge and the fire lit.
static func _hearth(w, defs, p) -> void:
	var tries := tries_for(defs, p)
	w.dreaming["tries"] = tries
	w.dreaming["lesson"] = {"min": 0, "rounds": 0}
	for sk in tries:
		for s in TRY_KIT.get(sk, []):
			_give(w, p, String(s.item), int(s.qty))
	for it in GIFT_ITEMS:
		if Lazy.l("res://sim/systems/kindness.gd").giftable(defs, it):
			_give(w, p, it, 1)
			break
	if not w.depleted.has("fell_timber"):
		w.depleted["fell_timber"] = {}
	w.depleted["fell_timber"][Vector2i(HEARTH_STUMP[0], HEARTH_STUMP[1])] = w.time + 400 * Clock.DAY
	if defs.has("animals", "goat"):
		var Animals = Lazy.l("res://sim/systems/animals.gd")
		var g = Animals.spawn_at(w, defs, "goat", Vector2i(27, 13))
		if g != null:
			g.owner = w.homestead
			g.persistent = true
	for s in w.structures:
		if defs.get_def("structures", String(s.type)).has("burns"):
			s["fuel"] = maxf(float(s.get("fuel", 0.0)), 24.0)


## The skills a dreamer tries on the Hearth: every skill they know at level 1 or more, in the data's
## order (the apprenticeship's among them), then the hollow art if they know it. 1.7: but what the
## first night taught (TAUGHT_FIRST).
static func tries_for(defs, p) -> Array:
	var out := []
	for sk in defs.listed("skills"):
		if float(p.skills.get(String(sk), 0.0)) < 1.0:
			continue
		if String(sk) in TAUGHT_FIRST:
			if String(sk) == "hunting" and String(p.ai.get(Lazy.l("res://sim/systems/apprentice.gd").KEY, "")) == "hunting":
				out.append("hunting")
		elif Lazy.l("res://sim/systems/skill_split.gd").taught_by_people(String(sk)):
			out.append(String(sk))
	if p.spells.has(ART):
		out.append(ART)
	return out


## The first of CRAFTS whose process exists (the dream teaches it if the dreamer doesn't know it).
static func craft_for(defs, _p) -> String:
	for c in CRAFTS:
		if defs.has("processes", c):
			return c
	return ""


# --- reading it --------------------------------------------------------------------------------

static func active(world) -> bool:
	return world != null and not world.dreaming.is_empty()


static func night_of(world) -> String:
	return String(world.dreaming.get("night", "shore")) if active(world) else ""


## The night's steps, in the banner's order.
static func steps(world) -> Array:
	match night_of(world):
		"shore":
			return SHORE_STEPS
		"hearth":
			var out: Array = HEARTH_STEPS.filter(func(s): return String(s.id) != "aim" or int(world.dreaming.get("aimed", 0)) == 0)
			for sk in world.dreaming.get("tries", []):
				out.append({"id": "try:" + String(sk), "target": "do" if String(sk) != "social" else "talk", "words": "", "skill": String(sk)})
			out.append(HEARTH_SLEEP)
			return out
	return []


## The step the banner shows: the first not yet done, or {} when all are.
static func current(world) -> Dictionary:
	if not active(world):
		return {}
	var seen: Dictionary = world.dreaming.get("seen", {})
	for s in steps(world):
		if not seen.has(String(s.id)):
			return s
	return {}


static func done(world) -> bool:
	return active(world) and not steps(world).is_empty() and current(world).is_empty()


## 0.99.1 (the designer, NPE notes: "it is four minigames, but the lesson timer looks like it's
## more"): how far the dream's lesson is, 0..1, by whichever ends it first (its two hours, or its
## four games); -1 when not in the dream's lesson.
static func lesson_share(world) -> float:
	if not active(world) or world.dreaming.get("seen", {}).has("lesson") or not world.dreaming.has("lesson"):
		return -1.0
	var l: Dictionary = world.dreaming.get("lesson", {})
	return clampf(maxf(float(l.get("min", 0)) / float(LESSON_MINUTES), float(l.get("rounds", 0)) / float(LESSON_ROUNDS)), 0.0, 1.0)


## 0.99.1: the dream's lesson games played so far (its own count, to LESSON_ROUNDS).
static func lesson_rounds(world) -> int:
	return int(world.dreaming.get("lesson", {}).get("rounds", 0)) if active(world) else 0


## How many steps are done, of how many.
static func progress(world) -> Array:
	if not active(world):
		return [0, 0]
	var seen: Dictionary = world.dreaming.get("seen", {})
	var all := steps(world)
	var n := 0
	for s in all:
		if seen.has(String(s.id)):
			n += 1
	return [n, all.size()]


## The banner's words for a step.
## 1.3 (dream_time_words; a newcomer's playtest: "Night is coming" at 10:05, "The night passes" at
## 16:20): the dream's words about the time of day follow its clock. The sleep step's opening, by the
## hour against the season's sunrise and sunset.
static func sleep_opening(world, defs) -> String:
	var dl: Array = Clock.daylight_hours(world.time, defs.config.calendar)
	var h := float(world.time % Clock.DAY) / Clock.HOUR
	if h >= float(dl[1]) or h < float(dl[0]):
		return "Night has fallen."
	if h >= float(dl[1]) - 3.0:
		return "Night is coming."
	return "Time for a sleep."


## The card after a night's last step: "The night passes" once woken in the morning, else the dream
## moves on (a daytime nap is no night).
static func passes_words(world, defs) -> String:
	var dl: Array = Clock.daylight_hours(world.time, defs.config.calendar)
	var h := float(world.time % Clock.DAY) / Clock.HOUR
	return "The night passes" if h >= float(dl[0]) - 1.0 and h < float(dl[0]) + 4.0 else "The dream moves on"


static func words(world, defs, s: Dictionary) -> String:
	var t := String(s.get("words", ""))
	var id := String(s.get("id", ""))
	if id == "sleep" and t.begins_with("Night is coming."):
		t = sleep_opening(world, defs) + t.trim_prefix("Night is coming.")
	elif id in ["rabbit", "pelts"]:
		t = t % rabbit_words(world)
	elif id == "worn":
		t = t % ("The hood went on by itself, as you wore nothing better. " if hood_on(world, defs) else "")
	elif id == "answer":
		var asker = _asker(world)
		t = t % (String(asker.name) if asker != null else "Someone")
		if asker != null and world.pc_entity().ai.has("offer"):
			t = "%s wants a word. Answer them." % asker.name
	elif id == "lesson":
		var teacher = teacher_of(world)
		if teacher != null:
			t = "%s is teaching you. Stand beside them, or tap Practise for the lesson's game." % teacher.name
		else:
			t = "Ask someone to teach you: Talk, then ask to be taught. A lesson is short here."
	elif id.begins_with("try:"):
		var sk := String(s.get("skill", id.substr(4)))
		t = String(TRY_WORDS.get(sk, TRY_WORDS_ANY))
		if sk == "crafting":
			var c := String(world.dreaming.get("craft", ""))
			t = t % (String(defs.get_def("processes", c).get("label", c)).to_lower().trim_prefix("make ") if c != "" and defs.has("processes", c) else "something")
		elif not TRY_WORDS.has(sk):
			t = t % String(defs.get_def("skills", sk).get("label", sk)).to_lower()
	return t


## The lowest a need may fall in this world (0 outside a dream).
static func floor_of(world) -> float:
	return FLOOR if not world.dreaming.is_empty() else 0.0


## 0.99 (npe_isle_pace): how fast the isles' folk walk (1 for the dreamer and outside a dream).
static func pace(world, e) -> float:
	return FOLK_PACE if e.id != world.pc and not world.dreaming.is_empty() and world.arena.is_empty() else 1.0


## Who is teaching the dreamer now, or null.
static func teacher_of(world):
	var pc_id := int(world.pc)
	for e in world.living_people():
		if e.action != null and String(e.action.get("type", "")) == "teach" and int(e.action.get("student", -1)) == pc_id:
			return e
	for e in world.living_people():
		var c = e.ai.get("commit")
		if c is Dictionary and String(c.get("kind", "")) == "teach" and int(c.get("for", -1)) == pc_id:
			return e
	return null


static func _asker(world):
	var id := int(world.dreaming.get("asker", -1))
	var e = world.entities.get(id)
	return e if e != null and e.alive else null


# --- seeing the acts ---------------------------------------------------------------------------

## From World.record while dreaming: an event of the dreamer's that is one of the steps' acts.
static func saw(world, ev: Dictionary) -> void:
	var pc_id := int(world.pc)
	var who: Array = ev.get("who", [])
	if who.is_empty():
		return
	var data: Dictionary = ev.get("data", {})
	var hearth := String(world.dreaming.get("night", "shore")) == "hearth"
	var act := ""
	match String(ev.kind):
		"made":
			if int(who[0]) == pc_id:
				var defs = world._defs
				var pid := String(data.get("process", ""))
				if defs != null and defs.has("processes", pid):
					var k := String(defs.get_def("processes", pid).get("kind", ""))
					act = "gather" if k == "gather" else ("craft" if k == "craft" else "")
					if not hearth and STEP_OF.has(pid):   # 1.6: water drawn, and the first hunt's
						act = STEP_OF[pid]   # (0.99: on the Hearth, a work done is its skill tried: `worked`)
		"satisfied":
			if int(who[0]) == pc_id:
				act = {"food": "eat", "water": "drink"}.get(String(data.get("need", "")), "")
				if (data.get("used", {}) as Dictionary).has("cooked_meat"):
					mark(world, "meal")   # 1.6
		"hunted":   # 1.6: whatever they brought down
			if int(who[0]) == pc_id and not hearth:
				act = "rabbit"
				var n := int(world.dreaming.get("rabbits", 0)) + 1
				world.dreaming["rabbits"] = n
				if int((data.get("drops", {}) as Dictionary).get(PELT, 0)) < 1 and world._defs != null:   # 1.7: a pelt from each, into the pack, however full it is
					_hand(world, world.entities[pc_id], PELT, 1)
				if n >= RABBITS:
					mark(world, "pelts")
		"built":
			if int(who[0]) == pc_id:
				act = "campfire" if String(data.get("type", "")) == "campfire" else ""
				if hearth and "construction" in world.dreaming.get("tries", []):
					act = "try:construction"   # 1.7: raised, not only begun
		"chatted":
			if who.has(pc_id):
				act = "talk"
		"wrote_plan", "plan_ruined":   # 1.7: the writing at its end, whichever way it went
			if int(who[0]) == pc_id:
				act = "try:calligraphy"
		"favour", "gift":   # 0.99: a good turn done (the dreamer the giver)
			if int(who[0]) == pc_id:
				act = "kindness"
		"offer_accepted", "offer_declined", "offer_lapsed":   # 0.99: answering someone who came to ask
			if int(who[0]) == pc_id:
				act = "answer"
		"goal_set":
			if int(who[0]) == pc_id:
				act = "aim"
		"practised":
			if int(who[0]) == pc_id and hearth:
				var l: Dictionary = world.dreaming.get("lesson", {})
				l["rounds"] = int(l.get("rounds", 0)) + 1
				world.dreaming["lesson"] = l
		"cast":
			if int(who[0]) == pc_id:
				act = "try:" + ART if data.has("from") and int(data.get("from", -1)) != pc_id else "try:magic"
		"woke":
			if int(who[0]) == pc_id:
				act = "sleep"
	if act != "":
		if act.begins_with("try:") and not act.substr(4) in world.dreaming.get("tries", []):
			return
		mark(world, act)
		if hearth and act in ["talk", "kindness"] and "social" in world.dreaming.get("tries", []):
			mark(world, "try:social")   # (talking people round is chatting and good turns)


static func mark(world, act: String) -> void:
	var seen: Dictionary = world.dreaming.get("seen", {})
	if not seen.has(act):
		seen[act] = world.time
		world.dreaming["seen"] = seen


## 1.7 (npe_steps_wait): from Work.tick, a round of work the dreamer has finished: on the Hearth, its skill tried.
static func worked(world, defs, e, pid: String) -> void:
	if int(e.id) != int(world.pc) or night_of(world) != "hearth":
		return
	var sk := String(defs.get_def("processes", pid).get("skill", ""))
	if sk in world.dreaming.get("tries", []) and String(TRY_DOES.get(sk, pid)) == pid:
		mark(world, "try:" + sk)


## 1.7: what only has to be looked at, each game minute and from the screen's banner (time stands still when a
## work ends or the pad is let go): the first steps walked, and what the step uses still in the pack.
static func look(world, defs) -> void:
	if not active(world) or night_of(world) == "vision":
		return
	var pc = world.pc_entity()
	if pc == null or pc.pos == null:
		return
	if not world.dreaming.get("seen", {}).has("walk") and (pc.action == null or String(pc.action.get("type", "")) != "walk"):
		var from: Array = world.dreaming.get("from", [])
		if from.size() >= 2 and maxi(absi(pc.pos.x - int(from[0])), absi(pc.pos.y - int(from[1]))) >= WALK_TILES:
			mark(world, "walk")
	if pc.action != null or not pc.combat.is_empty():
		return
	var id := String(current(world).get("id", ""))
	for s in (TRY_KIT.get(id.substr(4), []) if id.begins_with("try:") else SHORE_KIT.get(id, [])):
		_hand(world, pc, String(s.item), int(s.qty) - Inventory.count(pc.inventory, String(s.item)))


## Into the pack, with what is there of it.
static func _hand(world, pc, item: String, qty: int) -> void:
	if qty > 0 and world._defs != null and world._defs.has("items", item):
		Inventory.add(pc.inventory, item, qty)
		world.ledger_change(item, qty)


## Whether the hood they sewed is on their head.
static func hood_on(world, defs) -> bool:
	var pc = world.pc_entity()
	return pc != null and Lazy.l("res://sim/systems/needs.gd").worn(defs, pc).values().has(HOOD)


## How many of a step's count are in hand, of how many ([] for a step that counts nothing): the banner
## shows the picture and "1/3".
static func tally(world, s: Dictionary) -> Array:
	return [mini(int(world.dreaming.get("rabbits", 0)), RABBITS), RABBITS] if s.has("count") else []


## Sim phase 5, every minute while dreaming: the walk; on the Hearth, someone coming to ask, the
## lesson's time, and the skills tried.
static func minute(world, defs) -> void:
	if world.dreaming.is_empty():
		return
	var pc = world.pc_entity()
	if pc == null or pc.pos == null:
		return
	var seen: Dictionary = world.dreaming.get("seen", {})
	look(world, defs)
	if String(world.dreaming.get("night", "")) != "hearth":
		_hunt(world, defs, pc)
		if not seen.has("village") and (Lazy.l("res://sim/systems/places.gd").area(world, "homestead") as Rect2i).has_point(pc.pos):
			mark(world, "village")
		return
	var cur := String(current(world).get("id", ""))
	if cur == "answer" and not seen.has("answer"):
		_come_to_ask(world, defs, pc)
	if not seen.has("lesson"):
		var l: Dictionary = world.dreaming.get("lesson", {})
		var t = teacher_of(world)
		if t != null and t.action != null and String(t.action.get("type", "")) == "teach":
			l["min"] = int(l.get("min", 0)) + 1
			world.dreaming["lesson"] = l
		# 1.7: the fourth game's half hour first (Sim.PRACTICE_SECONDS): the teacher stays it out, to its last minute
		var round_end: int = int(t.ai.commit.get("round_until", 0)) if t != null and t.ai.get("commit") is Dictionary else 0
		if (int(l.get("min", 0)) >= LESSON_MINUTES or int(l.get("rounds", 0)) >= LESSON_ROUNDS) and world.time >= round_end - Clock.MINUTE:
			mark(world, "lesson")
			end_lesson(world)
	if at_fire(cur):
		for st in world.structures:   # 1.7: a try's fire never burns out before it
			if st.has("fuel") and defs.get_def("structures", String(st.type)).has("burns"):
				st["fuel"] = maxf(float(st.get("fuel", 0.0)), 2.0)
	if pc.action != null:
		return   # 1.7 (npe_steps_wait): not while it is still under way
	var start: Dictionary = world.dreaming.get("skills", {})
	for sk in world.dreaming.get("tries", []):
		var k := "try:" + String(sk)
		if seen.has(k) or String(sk) in [ART, "construction"] or TRY_DOES.has(String(sk)):   # (a building half raised has taught a little already)
			continue
		if float(pc.skills.get(String(sk), 0.0)) >= float(start.get(String(sk), 0.0)) + TRY_GAIN:
			mark(world, k)


## 1.6 (dream_first_hunt, dream_draw_water): the first night's works that are steps of their own.
const STEP_OF := {"draw_water": "draw", "cut_thatch": "thatch", "make_sling": "sling", "cook_meat": "cook", "sew_fur_hood": "hood"}


static func at_fire(step: String) -> bool:
	return step in ["try:cooking", "try:medicine", "try:smithing"]


## The first night's hunt, each minute: while there is a rabbit to shoot, one about (the isle has no
## wild beasts of its own: Sim.DREAM_STILL); the campfire alight to cook on; and the meat cooked, somebody hungry enough to eat it.
## `persistent`: the isle's own folk leave it to the dreamer (HuntChore.is_game).
static func _hunt(world, defs, pc) -> void:
	var cur := String(current(world).get("id", ""))
	if cur in ["rabbit", "pelts"] and nearest_rabbit(world, RABBIT_NEAR) == null and defs.has("animals", "rabbit"):
		var at := _rabbit_spot(world, pc.pos)
		if at.x >= 0:
			for id in world.entity_ids():   # (the ones that got away go to ground)
				var a = world.entities[id]
				if a.kind == "animal" and a.alive and String(a.animal) == "rabbit" and a.combat.is_empty():
					a.alive = false
					a.pos = null
			var r = Lazy.l("res://sim/systems/animals.gd").spawn_at(world, defs, "rabbit", at)
			r.persistent = true
	elif cur == "cook":
		for s in world.structures:   # (a dream's fire waits for the hunter, however long the hunt was)
			if String(s.type) == "campfire":
				s["fuel"] = maxf(float(s.get("fuel", 0.0)), 2.0)
	elif cur == "meal" and float(pc.needs.get("food", 0.0)) > HUNT_FOOD:
		pc.needs["food"] = HUNT_FOOD


## Open ground for a rabbit, off the village's own: RABBIT_OFF to one side of the dreamer, where a phone
## shows it (the banner is above them); with none there, the first found going round, further and further.
static func _rabbit_spot(world, from: Vector2i) -> Vector2i:
	var area: Rect2i = Lazy.l("res://sim/systems/places.gd").area(world, "homestead")
	var spots := []
	for y in [0, 1, -1, 2, -2, 3]:
		for x in [-RABBIT_OFF, RABBIT_OFF]:
			spots.append(Vector2i(x, y))
	for r in range(RABBIT_OFF, RABBIT_OUT):
		for x in range(-r, r + 1):
			for y in range(-r, r + 1):
				if maxi(absi(x), absi(y)) == r:
					spots.append(Vector2i(x, y))
	for o in spots:
		var p: Vector2i = from + o
		if world.map.in_bounds(p) and world.map.walkable(p) and not area.has_point(p) and not world.map.has_tag(p, "forest") \
				and world.structure_at(p) == null:
			return p
	return Vector2i(-1, -1)


## The living rabbit nearest the dreamer, within `within` tiles, or null.
static func nearest_rabbit(world, within := 1 << 20):
	var pc = world.pc_entity()
	var best = null
	var bd := within + 1
	for id in world.entity_ids():
		var a = world.entities[id]
		if a.kind != "animal" or not a.alive or a.pos == null or String(a.animal) != "rabbit":
			continue
		var d: int = maxi(absi(a.pos.x - pc.pos.x), absi(a.pos.y - pc.pos.y))
		if d < bd:
			bd = d
			best = a
	return best


## "There's a rabbit to the north-east." for the banner.
static func rabbit_words(world) -> String:
	var a = nearest_rabbit(world)
	if a == null:
		return "There's a rabbit about."
	return "There's a rabbit to the %s." % Lazy.l("res://sim/systems/places.gd").bearing(Rect2i(world.pc_entity().pos, Vector2i.ONE), a.pos)


# --- where it is ---------------------------------------------------------------------------------

## 1.7 (npe_arrow_to_things; the designer: "Do the arrow flag thing to help the player find things like reeds, they
## don't know what the tile looks like at this point"): what the step asks for on the ground, as [tile, its
## name] (and a 1 for a beast, whose flag stands over it), or [] when it asks for nothing there. Flags.asked shows it as the flags of what the player said yes
## to are shown: a pennant with its name on the land and the maps, and an arrow at the screen's edge toward it.
## Ground is chosen once a step (`dreaming.at`), so the flag doesn't hop about as they walk.
const GROUND := {"gather": ["berries", "forage_berries", "Berries"], "drink": ["water", "", "Stream"], "draw": ["water", "", "Stream"],
		"thatch": ["reeds", "cut_thatch", "Reeds"], "try:hunting": ["forest", "", "Wood"]}
const BUILT := {"cook": ["campfire", "Your campfire"], "sleep": ["hut", "Hut"], "try:cooking": ["campfire", "Fire"], "try:medicine": ["campfire", "Fire"],
		"try:smithing": ["forge", "Forge"], "try:melee": ["training_yard", "Training yard"], "try:ranged": ["archery_butts", "Targets"], "try:farming": ["field", "Field"]}

static func spot(world, defs) -> Array:
	var pc = world.pc_entity()
	if pc == null or pc.pos == null:
		return []
	var id := String(current(world).get("id", ""))
	if GROUND.has(id):
		var g: Array = GROUND[id]
		var at: Array = world.dreaming.get("at", [])
		if at.size() == 3 and String(at[0]) == id and _ground_ok(world, g, Vector2i(int(at[1]), int(at[2]))):
			return [Vector2i(int(at[1]), int(at[2])), String(g[2])]
		# (the stream by the clearing they woke in, wherever the berries took them: the shore's inlets have two banks too)
		var p := _nearest_ground(world, g, world.map.spawn if String(g[0]) == "water" else pc.pos)
		if p.x < 0:
			return []
		world.dreaming["at"] = [id, p.x, p.y]
		return [p, String(g[2])]
	if BUILT.has(id):
		var s = _nearest_built(world, String(BUILT[id][0]), pc.pos)
		return [_foot(defs, s), String(BUILT[id][1])] if s != null else []
	match id:
		"campfire", "try:construction":   # the plan laid out, to walk up to
			for pl in world.plans:
				var type := String(pl.get("type", ""))
				if type == ("campfire" if id == "campfire" else "standing_torch"):
					return [Vector2i(int(pl.pos[0]), int(pl.pos[1])), String(defs.get_def("structures", type).label)]
		"rabbit", "pelts":
			var a = nearest_rabbit(world)
			return [a.pos, "Rabbit", 1] if a != null else []
		"village":
			return [(Lazy.l("res://sim/systems/places.gd").area(world, "homestead") as Rect2i).get_center(), PLACE_NAME]
		"try:animal_handling":
			for eid in world.entity_ids():
				var e = world.entities[eid]
				if e.kind == "animal" and e.alive and e.pos != null and String(e.animal) == "goat":
					return [e.pos, "Goat", 1]
		"try:oaksinging":
			return [Vector2i(HEARTH_STUMP[0], HEARTH_STUMP[1]), "Stump"]
	return []


static func _ground_ok(world, g: Array, p: Vector2i) -> bool:
	if String(g[0]) == "water" and not _a_stream(world, p):
		return false
	return world.map.has_tag(p, String(g[0])) and (String(g[1]) == "" or not Lazy.l("res://sim/systems/work.gd").depleted(world, p, String(g[1])))


## Water with a bank on each side of it a few steps off (the open water round the isle has only one), and
## clear of the reeds: what looks like a stream, and is drunk from as one.
static func _a_stream(world, p: Vector2i) -> bool:
	for y in range(-2, 3):
		for x in range(-2, 3):
			if world.map.has_tag(p + Vector2i(x, y), "reeds"):
				return false
	for along in [Vector2i(1, 0), Vector2i(0, 1)]:
		var banks := 0
		for way in [1, -1]:
			for k in range(1, 4):
				if world.map.in_bounds(p + along * way * k) and world.map.walkable(p + along * way * k):
					banks += 1
					break
		if banks == 2:
			return true
	return false


## The nearest tile of a step's ground with somewhere to stand on it or beside it, going out ring by ring.
static func _nearest_ground(world, g: Array, from: Vector2i) -> Vector2i:
	for r in range(0, maxi(world.map.width, world.map.height)):
		var best := Vector2i(-1, -1)
		var bd := 1 << 30
		for y in range(-r, r + 1):
			for x in range(-r, r + 1):
				if maxi(absi(x), absi(y)) != r:
					continue
				var p := from + Vector2i(x, y)
				var d: int = x * x + y * y
				if d >= bd or not world.map.in_bounds(p) or not _ground_ok(world, g, p):
					continue
				if world.map.walkable(p) or [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)].any(func(o): return world.map.in_bounds(p + o) and world.map.walkable(p + o)):
					best = p
					bd = d
		if best.x >= 0:
			return best
	return Vector2i(-1, -1)


static func _nearest_built(world, type: String, from: Vector2i):
	var best = null
	var bd := 1 << 30
	for s in world.structures:
		var d: int = maxi(absi(int(s.pos[0]) - from.x), absi(int(s.pos[1]) - from.y))
		if String(s.type) == type and d < bd:
			bd = d
			best = s
	return best


## The middle of a building's near side.
static func _foot(defs, s: Dictionary) -> Vector2i:
	var fp: Array = defs.get_def("structures", String(s.type)).get("footprint", [1, 1])
	return Vector2i(int(s.pos[0]) + int(fp[0]) / 2, int(s.pos[1]) + int(fp[1]) - 1)


## What the dreamer eats first: the meat they cooked, when that is the step ("" otherwise).
static func eats_first(world) -> String:
	return "cooked_meat" if not world.dreaming.is_empty() and String(current(world).get("id", "")) == "meal" else ""


## 0.99 (npe_short_lesson: "Make it about 2 hours, or 4 minigames"): the lesson is over; the teacher
## lets the dreamer go.
static func end_lesson(world) -> void:
	var t = teacher_of(world)
	if t == null:
		return
	var c = t.ai.get("commit")
	if c is Dictionary and String(c.get("kind", "")) == "teach":
		c["until"] = world.time
		c["left"] = 0
		c.erase("round_until")
	if t.action != null and String(t.action.get("type", "")) == "teach":
		t.action = null
	t.ai["next_think"] = 0


## The one who comes to ask: the folk with a lesson to offer the dreamer (a skill they know well
## that the dreamer doesn't try tonight, and that has a practice game), the nearest first. They walk
## over, and from ASK_NEAR make the offer (Offers.make: the offer card the screen raises).
static func _come_to_ask(world, defs, pc) -> void:
	if pc.ai.has("offer") or (pc.action != null and String(pc.action.get("type", "")) == "sleep"):
		return
	var asker = _asker(world)
	if asker == null:
		var best = null
		var best_d := 1 << 30
		for e in world.living_people():
			if e.id == pc.id or lesson_for(defs, e, pc, world.dreaming.get("tries", [])) == "":
				continue
			var d: int = maxi(absi(e.pos.x - pc.pos.x), absi(e.pos.y - pc.pos.y))
			if d < best_d:
				best_d = d
				best = e
		if best == null:
			mark(world, "answer")   # (nobody has anything to offer: the step can't be done)
			return
		asker = best
		world.dreaming["asker"] = int(asker.id)
	if asker.pos == null:
		return
	var d: int = maxi(absi(asker.pos.x - pc.pos.x), absi(asker.pos.y - pc.pos.y))
	if d <= ASK_NEAR:
		if asker.action != null and String(asker.action.get("type", "")) == "walk":
			asker.action = null
		var sk := lesson_for(defs, asker, pc, world.dreaming.get("tries", []))
		Lazy.l("res://sim/systems/offers.gd").make(world, defs, asker, {"what": "teach", "skill": sk})
		return
	if asker.action == null or String(asker.action.get("type", "")) != "walk":
		var Commands = Lazy.l("res://sim/core/commands.gd")
		for off in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1), Vector2i(1, 1), Vector2i(-1, -1)]:
			var to: Vector2i = pc.pos + off
			if world.map.walkable(to) and world.structure_at(to) == null:
				asker.action = null
				if Commands.apply(world, defs, {"type": "walk_to", "x": to.x, "y": to.y, "who": asker.id}) == "":
					asker.ai["next_think"] = world.time + Clock.HOUR
					break


## What `e` could offer to teach `pc` in the dream: their best skill that isn't taught-gated (every
## skill has a practice game: view/minigames.gd GAMES; 1.1, social_minigame: Social's too, so it is
## no longer passed over), is a level above the dreamer's, and isn't one tried tonight; "" if none.
static func lesson_for(defs, e, pc, tries: Array) -> String:
	var best := ""
	var best_l := 0.0
	for sk in e.skills:
		var s := String(sk)
		if s in tries or not defs.has("skills", s) or not Lazy.l("res://sim/systems/skill_split.gd").taught_by_people(s) or bool(defs.get_def("skills", s).get("taught_gated", false)):
			continue
		var l := float(e.skills[sk])
		if l >= float(pc.skills.get(s, 0.0)) + 1.0 and l > best_l:
			best_l = l
			best = s
	return best


# --- waking ------------------------------------------------------------------------------------

## The skills the dreamer raised: {skill: [the real character's level, the dream's]}.
static func learned(dream, real) -> Dictionary:
	var out := {}
	var dp = dream.pc_entity()
	var rp = real.entities.get(int(dream.dreaming.get("real_pc", real.pc)))
	if dp == null or rp == null:
		return out
	for sk in dp.skills:
		var now := float(dp.skills[sk])
		var was := float(rp.skills.get(sk, 0.0))
		if now > was + 0.0001:
			out[sk] = [was, now]
	return out


## Waking (0.99, apprentice: the designer, "nothing else learned in the tutorial dream carries over:
## the dream is a teaser; real learning means finding teachers"): nothing of the dream crosses, the
## skills raised there included (they were carried until 0.99). The apprenticeship chosen between
## the first night and the second (systems/apprentice.gd, on the real character) is what a new
## character starts with. Returns what was carried: {}.
static func wake(_dream, _real) -> Dictionary:
	return {}
