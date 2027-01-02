extends RefCounted
const Fire := preload("res://sim/systems/fire.gd")   # 1.5: a lantern's light in nights
const Chest := preload("res://sim/systems/chest.gd")   # 0.99
const Words := preload("res://sim/core/words.gd")   # 0.93: lists take the serial comma
## The Help screen's pages (view/help_screen.gd): how things work, topic by topic, in the
## game's own words. Numbers that matter are read from the definitions where they can be,
## so the pages keep up. No release notes or patch notes: the pages say how things work now.

const HUD := preload("res://view/hud.gd")   # 0.72: how many notifications the bell keeps
const Stances := preload("res://sim/systems/stances.gd")   # 0.41
const S := preload("res://sim/systems/snares.gd")   # 0.96: snares set on the map
const Cards := preload("res://sim/systems/cards.gd")   # 0.75
const Settling := preload("res://sim/systems/settling.gd")   # 0.56: partners from far away
const News := preload("res://sim/systems/news.gd")   # 0.38
const Livestock := preload("res://sim/systems/livestock.gd")   # 0.38 playtest: the nest
const Sward := preload("res://sim/systems/sward.gd")   # 0.68: fescue sown in pens
const Comfort := preload("res://sim/systems/comfort.gd")   # 0.39: expectations and feasts
const Story := preload("res://sim/systems/story.gd")   # 0.39: the storyteller
const Petitions := preload("res://sim/systems/petitions.gd")
const Buildings := preload("res://sim/systems/buildings.gd")   # 0.40: what each building is for
const Upgrades := preload("res://sim/systems/upgrades.gd")   # 0.46: raising what stands
const Wear := preload("res://sim/systems/wear.gd")   # 0.47: wear, mending, ruin
const Drench := preload("res://sim/systems/drench.gd")   # 0.98: storms drench
const GearMarks := preload("res://view/gear_marks.gd")   # 0.60: the glow, shields and flames on a picture
const Building := preload("res://sim/systems/building.gd")
const Clock := preload("res://sim/core/clock.gd")   # 0.54: a planting's years
const Arms := preload("res://sim/systems/arms.gd")   # 0.42: arms (the weapons' table, armour by slot)
const Farming := preload("res://sim/systems/farming.gd")   # 0.45: rain waters the fields
const Priorities := preload("res://sim/systems/priorities.gd")   # 0.46: fresh food and fields
const Kindness := preload("res://sim/systems/kindness.gd")   # 0.46: thanks for a building
const Graves := preload("res://sim/systems/graves.gd")   # 0.45: graves
const Welcome := preload("res://sim/systems/welcome.gd")   # 0.96: asking the head to move in
const Unmake := preload("res://sim/systems/unmake.gd")   # 0.46: taking things apart
const Remedies := preload("res://sim/systems/remedies.gd")   # 0.46: remedies
const Poison := preload("res://sim/systems/poison.gd")   # 0.46: poison
const Leanings := preload("res://sim/systems/leanings.gd")   # 0.46: what villagers lean to learning
const Tools := preload("res://sim/systems/tools.gd")   # 0.54.2: tools in tiers
const Casting := preload("res://sim/systems/casting.gd")   # 0.58: staves and idols
const Doors := preload("res://sim/systems/doors.gd")   # 0.49: doors
const Combat := preload("res://sim/systems/combat.gd")   # 0.50.3: what an unprovoked attack costs
const Disease := preload("res://sim/systems/disease.gd")   # 0.95: hours abed (Sickness)
const Sight := preload("res://sim/systems/sight.gd")   # 0.50: who needs you
const Tutor := preload("res://sim/systems/tutor.gd")   # 0.82: offering to teach
const Asks := preload("res://sim/systems/asks.gd")     # 0.50: being asked
const Services := preload("res://sim/systems/services.gd")   # 0.59: services
const Training := preload("res://sim/systems/training.gd")   # 0.52: the training yard and the butts
const TradeRules := preload("res://sim/systems/trade.gd")   # 0.50.3: animals bartered for
const Work := preload("res://sim/systems/work.gd")   # 0.60: gathering yields by skill
const Calligraphy := preload("res://sim/systems/calligraphy.gd")   # 0.68: written plans
const Hemp := preload("res://sim/systems/hemp.gd")   # 0.68: hemp retted in water
const PlainNotes := preload("res://view/plain_notes.gd")   # the data's notes without their release tags
const Salt := preload("res://sim/systems/salt.gd")   # 0.77: salted ground
const Supply := preload("res://sim/systems/supply.gd")   # 0.86: plans given up, stone from rubble
const Atlas := preload("res://sim/systems/atlas.gd")   # 0.79: the world of maps
const GROUPS := [
	["Living", ["day", "needs", "mood", "sleep", "fire", "light", "food", "seasons", "sickness", "remedies", "hardening"]],
	["Working", ["pad", "do", "pack", "gathering", "exploring", "travel", "cooking", "building", "clothes", "farming", "livestock", "smithing", "calligraphy", "hemp"]],
	["People", ["talking", "household", "villages", "gods", "faith", "aims", "nature", "peoples", "calling", "offers", "friends", "work", "teaching", "skills", "trade", "news", "reputation", "raids", "groups", "bands", "pacts", "borders", "founding"]],
	["Danger", ["fighting", "stances", "formations", "injuries", "wolves", "magic", "dark", "trouble", "burning"]],
	["The long run", ["death", "newcomers", "world", "far", "history", "saving"]],
]

const TITLES := {
	"day": "The day and the clock", "needs": "Needs", "mood": "Mood and bad spells", "sleep": "Sleep", "fire": "Fire and warmth",
	"food": "Food, water and spoilage", "seasons": "Seasons and winter", "sickness": "Sickness", "hardening": "Hardening",
	"light": "Light in the dark", "calling": "Calling people over", "offers": "Offers", "skills": "Skills",
	"pad": "Walking", "do": "The Do sheet", "pack": "Pack & Storage", "gathering": "Gathering and hunting", "cooking": "Cooking and drying",
	"building": "Building", "clothes": "Clothes and gear", "farming": "Farming", "livestock": "Livestock", "smithing": "Smithing",
	"talking": "Talking to people", "peoples": "Elves, dwarves and orcs", "friends": "Friends and favours", "work": "Work and wages", "teaching": "Teaching and learning",
	"trade": "Trade", "news": "News and prices", "raids": "Raids", "groups": "Groups and leaders",
	"fighting": "Fighting", "stances": "Stances", "injuries": "Injuries and treatment", "wolves": "Wolves and refuge", "magic": "Magic", "dark": "Hollow magic",
	"death": "Death and succession", "newcomers": "New characters", "far": "The wider world", "history": "Stories and history", "saving": "Saving and exports",
	"trouble": "Trouble and fortune",   # 0.39
	"remedies": "Remedies and poison",   # 0.46
	"household": "Home and household",   # 0.50
	"villages": "Villages and their ways",   # 0.54
	"gods": "The gods",   # 0.81
	"faith": "Faith and the day of prayer",   # 0.60
	"aims": "What people live for",   # 0.54
	"nature": "Your nature",   # 0.54.2
	"reputation": "Reputation",   # 0.59
	"exploring": "Exploring",   # 0.40
	"travel": "Carts, tents, and boats",   # 0.62 (0.77: boats)
	"arena": "The Arena",   # 0.66
	"bands": "Your own band",   # 0.67
	"pacts": "Pacts and fealty",   # 0.69
	"borders": "Borders and draw",   # 0.78
	"founding": "Founding a village",   # 0.83
	"formations": "Formations",   # 0.67
	"world": "The world beyond the edge",   # 0.79 (sim/systems/atlas.gd)
	"calligraphy": "Plans and calligraphy",   # 0.68
	"hemp": "Hemp, paper and ink",   # 0.68
	"burning": "Fire-raising and razing",   # 0.77
}


## 0.79: band orders (sim/systems/orders.gd), for the bands page.
static func _orders_words() -> String:
	return ("[b]Orders[/b]: leading a band out, a row of orders sits over the status line; Menu → Your band and Do → Here have them too. Hold a button to read it. One order stands at a time, for everyone with you:\n" +
		"[b]Follow me[/b]: they keep near you, eat from their packs, and sleep when you do.\n" +
		"[b]Feed yourselves[/b]: they follow, eat, and drink from their packs, and gather food near you.\n" +
		"[b]Make camp here[/b]: where you stand. Everyone carrying a tent pitches it about you, and a campfire is laid beside you unless one is lit at hand. By night one keeps watch by the fire and wakes the camp, you too, at any trouble.\n" +
		"[b]Break camp[/b]: each strikes their own tent, then they follow you on.\n" +
		"[b]Wait here[/b]: they stay near where you are until you come back and call them.\n" +
		"[b]Free time until called[/b]: their own time, near here.\n" +
		"[b]Take to the boats[/b] (in the folded list, not the row): the boats moored near you are shared out among those with you, a helm and its crew to each. They follow your boat over the water and come ashore when you do.\n" +
		"[b]Raze the village[/b] (a raiding band's, in the folded list): everyone with a torch sets the village's buildings alight, one at a time.\n" +
		"[b]A bed for the night[/b]: out with the band, whoever has no tent of their own sleeps in the nearest free bed about the camp. A household's hut is still shut.\n" +
		"[b]Sharing packs[/b]: Eat and Drink take from the pack of one of your band beside you once yours is empty, and they do the same from yours. Pack & Storage has a tab for each of the band beside you. It's the band's, so nobody minds.\n" +
		"[b]A hand with your work[/b]: ask one of your band for help as you would anyone else.\n" +
		"[b]On the march[/b]: a band keeps a loose order about whoever leads it: those who fight hand to hand go beside and just behind the leader; shooters and casters go behind them; and anyone who can't fight at the back. When a fight starts they go into the formation's places (see Formations).\n" +
		"A fight brings them to you, whatever the order.")


## 0.92: Tend, a healer's trip (sim/systems/tend.gd), for the bands page.
static func _settle_words() -> String:   # 1.7 (sim/systems/settlers.gd)
	var S = load("res://sim/systems/settlers.gd")
	return ("[b]Striking out with a band[/b]: Talk → Band → Strike out. Ask whoever you want along on their Talk sheet, your partner too: Join my band? They are leaving home for good, so they weigh what they think of you, how happy they are where they are, and who they'd leave. Load your oxcart with %d days' food for everyone going, and whatever else you'll want. Set out, and walk past every village's border: the band eats from the cart on the way, for %d days at most. Then Talk → Band → Found a village here. It is a village at once, with a camp to sleep in and the first hut planned, and you needn't have lived there first. Young children turn up beside their parents once it's founded, unless their other parent stayed at home: then they stay too. The cart and its cow are the new village's, and what was in the cart goes into the camp while there's room.\n\n" % [int(S.FOOD_DAYS), int(S.MOST_DAYS)])


static func _tend_trip_words() -> String:
	return "[b]Tend[/b]: a healer's round to a village with someone sick or hurt that a healer could still treat (Talk → Band → Tend lists them). While you are there, each of your band who knows medicine treats its sick and hurt, the worst first, and you can treat others yourself. When you leave, the village thanks you for everyone the band treated: it thinks better of you, and gives goods if it can spare them.\n\n"


## 0.96: Seek a teacher (sim/systems/seek.gd), for the bands page.
static func _seek_trip_words(defs) -> String:
	var S = load("res://sim/systems/seek.gd")
	var W = load("res://sim/core/words.gd")
	var skills: Array = S.seekable(defs).map(func(sk): return String(defs.get_def("skills", sk).get("label", sk)).to_lower())
	return ("[b]Seek a teacher[/b]: for a skill nobody at home knows: one that must be taught (%s), or any other that nobody at home has a good hand at. Talk → Band → Seek a teacher lists each one with where the band goes first: the village of a teacher someone at home has heard of, or else the nearest village, to ask. A village with no teacher points the way if it knows of one; the band's news says where they were sent. The better your Social, the likelier you are to hear of a teacher, and the likelier a teacher is to say yes. With nowhere left to ask, or too long out, they come home.\n\n" +
		"[b]There[/b]: only you, the leader, learn, the usual way: a friend teaches, by doing, and by practising. The band earns its keep: the rest gather for the village's stores, and each day the household thinks a little better of you for it, so the teacher comes round to befriending you. A teacher who thinks badly of you, or shuns you, won't teach, and the band goes home. Once you have the skill, home you go.\n\n" +
		"[b]Home again[/b]: a skill you brought back is taught like any other: once you're good enough at it, offer a housemate a lesson, or teach whoever asks. Head of home, you can leave someone in charge for the search even going alone. Villages send seekers of their own too.\n\n") % [
		W.and_list(skills)]


## 0.92: the permanent band (sim/systems/camp_band.gd), for the bands page.
static func _permanent_words() -> String:
	return ("[b]A band for good[/b]: with a band gathered and not yet out, [b]Make it permanent[/b] (a second tap) turns it into a band that lives in the wild. You and everyone in it leave home for a camp pitched where you stand, or on the nearest ground outside every village's border; each one's partner and grown children are asked to come too (young children stay). The band lives as other bands do: it gathers, hunts, and keeps its fire by the camp, and its stores are its packs and whatever store you build at the camp.\n" +
		"[b]From camp[/b]: set any trip on the Band sheet, with no gathering first. [b]Move camp here[/b] brings the camp to where you stand; on land with nothing to gather this season the band grumbles and thinks less of you while it stays bare or hungry. [b]Ask for tribute[/b] at a village: its head pays or refuses by the band's strength and your name, and thinks less of you either way; refused, it keeps a watch, and raiding it is yours to choose. A village you raid may send a patrol at your camp.\n" +
		"[b]Who joins[/b]: Talk → Join my band? They weigh what they think of you, your band's name, how unhappy they are at home, their nature, and what keeps them home. The discontented come to a band with a name of their own accord too. Anyone who comes to think little enough of you leaves.\n" +
		"[b]The lead[/b]: one of the band can take it from you only by a challenge: the band stands with whoever it thinks better of, you with the edge. You can challenge back the same way. If you die, the band goes on under a new leader, and they are the first who can take on your life.\n" +
		"[b]Ending it[/b]: [b]Found a village here[/b] at the camp, once it would draw people as a new village must and the band has three days' food a head in the camp's stores (what is in the packs doesn't count): you its head, and the band its people. Or [b]Join[/b] a village whose head thinks well of you and has a bed free: everyone lives there from then on.\n\n")


## 0.77: the bands on the map (sim/systems/bands.gd), for the groups page.
static func _roving_words(defs) -> String:
	var b: Dictionary = defs.config.get("bands", {})
	if b.is_empty():
		return ""
	return ("[b]Bands grow[/b]: a band has a name and a memory. Each remembers every village it has dealt with: raids that got through, payments, refusals, and the times it was driven off. Realm lists every band on the map, and a tap shows its sheet: its leader and how known their name is, how many and how armed, where it camps, and what it has done to you and to each village. " +
		"A fed band that outnumbers a village asks it for tribute: goods, or a raid. It comes and camps near your home to ask, and the petition waits in Talk, saying who they are and what they've done here before. " +
		"Raiders take food first; with nobody awake to stop them they take weapons, armour, and coin too, and wear and wield what they take. Keeping a watch, walls, and fighters at home turns most raids back or holds them to food. " +
		"A band that is fed and winning draws in the unhappy, and grows. A beaten band loses heart, its people drift off, and its leader's name counts for less; every raid won and every payment makes it count for more. A band that grows too big splits, half going off under a leader of their own.\n\n" +
		"[b]Why people rob[/b]: hunger, mostly. But the greedy, thought little of at home, may take to the road when they hear of a rich village, and someone sent out of theirs may go to a band sooner than to strangers. Traders tell of riches at home too, and robbers from beyond the map come up the road after them. A fed band goes for the richest, worst guarded village it has heard of.\n\n" +
		"[b]Plenty that isn't shared[/b]: a village with far more than its neighbours, that never sends food or gifts, comes to be resented, and a jealous village is the likelier to raid it.\n\n")


## 0.50: lean and good years (sim/systems/years.gd), for the seasons page.
static func _years_words(defs) -> String:
	var y: Dictionary = defs.config.get("margin", {}).get("years", {})
	if y.is_empty():
		return ""
	return ("\n\n[b]Lean years and good ones[/b]: no two years are alike, and the whole country shares its luck. A season can be lean or kind, and they come in runs: a lean season is likely followed by another, so a year's stores see you through one bad year but not three. In a lean one the wild gives less, harvests come in short, and winter is colder; a kind one is the other way about. The signs show a season ahead: the old folk say so, the news carries it, and the season card says how this one is turning out and what's said of the next. When a lean one is foretold, households put more by and food is dearer to anyone who has heard.")


## 0.60: the gathering curve, in words and numbers from the data (the Skills and Do pages).
static func _curve_rule(defs) -> String:
	var c: Dictionary = defs.config.skills.get("curves", {})
	if c.is_empty():
		return ""
	var names := PackedStringArray()
	for sk in c:
		names.append(String(defs.get_def("skills", sk).label).to_lower())
	return ("[b]Gathering by skill[/b]: what the land gives a round of %s grows with the gatherer's skill: a beginner brings in well under half of it, it climbs steeply through the middle levels, and a master brings in three times or more. " +
			"The first levels come quickly and the last slowly: a few weeks of real work make a hand, and a master has given years to it. " +
			"Someone who forages day after day can feed a household from the land; a village of beginners has to farm, or go hungry. Crafts, the harvest, and the animals' milk and eggs rise more gently with skill.") % Words.and_list(names, "or")


## 0.96 (sim/systems/snares.gd): hunting small game wants a sling or a bow; snares are set on the map.
static func _snare_words(defs) -> String:
	return ("\n[b]Hunting small game[/b] is stalking the woods with a [b]sling or a bow in hand[/b] (no arrows are used up). Without one you can't hunt it: set snares instead. [b]Small game lives among standing trees[/b]: where the trees are felled, the game goes with them and comes back only as they grow again, so a village that cuts its woods down loses its game. Game also [b]keeps away from dug-out ground and a working smelter[/b], and there are [b]fewer fish in water beside a pit[/b]: hunt, snare, and fish further off.\n\n" +
		"[b]Snares[/b]: make one at Do → Craft from a pole and a rope (reed rope will do). Stand on woodland or meadow and Do → [b]Set a snare[/b]: it stays there, drawn on the map, and works the ground about it while you are away, so set it in the thick of the trees or the grass, not at an edge or by water. From spring to autumn, on good ground, it catches a rabbit every few days; fewer where the land is hunted out, and snares crowded into one wood share its rabbits, so spread them out. " +
		"One catch and the snare is [b]sprung[/b]: the rabbit hangs in it on the map until you come. Beside it, Do → [b]Reset the snare[/b] takes the catch and sets it again; [b]Collect the snare[/b] takes the catch and the snare back into your pack. Collect a catch before it spoils or a fox takes it. Now and then a rabbit tears the snare and gets away: make another. Hold a snare on the map to see what it holds." + _fish_trap_words(defs) + _tracks_words(defs))


## 1.1: fish traps (systems/snares.gd's second kind), from the data.
static func _fish_trap_words(defs) -> String:
	if not defs.has("structures", "fish_trap") or not defs.has("processes", "set_fish_trap"):
		return ""
	return "\n\n[b]Fish traps[/b]: a basket of withies made from two poles and a rope. Stand on the bank, right beside open water, and set it: it goes into the water beside you and fills with fish while you are away, a few at a time, the better the water the sooner, and fewer where the water is fished out. A full trap shows a little fish over it on the map. Empty it to take the fish and leave it set, or take it up to carry it away. Leave it full too long and an otter has the fish or they spoil, and now and then the fish break it and get free. Whoever at home sees to the snares in the morning sees to your traps near home too, and brings the fish to the stores."


## 1.1: looking for tracks (systems/tracks.gd), from the data.
static func _tracks_words(defs) -> String:
	if not defs.has("processes", "look_for_tracks"):
		return ""
	return "\n\n[b]Tracks[/b]: in the woods, [b]Look for tracks[/b] to read the ground about you. If there is game within reach, footprints show on the map for an hour, leading toward it: fresh ones to a beast nearby, old ones toward the stretch of land where the game is thickest. The better a hunter you are, the further you read the ground, and a practised hunter can tell what made them."


## 0.60: a skilled snarer's pelts (a find with `by_level`), from the data.
static func _pelt_words(defs) -> String:
	if not defs.has("processes", "hunt_small_game"):
		return ""
	var d: Dictionary = defs.get_def("processes", "hunt_small_game")
	for f in d.get("finds", []):
		if f.has("by_level"):
			return " A practised hunter sometimes brings home a %s with the meat; four stitch into a hide." % String(defs.get_def("items", String(f.item)).label).to_lower()
	return ""


## 0.46: "1 water, 4 berries" for a process's inputs.
static func _recipe_inputs(defs, d: Dictionary) -> String:
	var need := PackedStringArray()
	for i in d.get("inputs", []):
		need.append(defs.count_words(String(i.item), int(i.qty)))
	return Words.and_list(need)


## 0.45: "2 stone" for a structure's materials ("nothing" if none).
static func _inputs_words(defs, id: String) -> String:
	var need := PackedStringArray()
	for i in defs.get_def("structures", id).get("build", {}).get("inputs", []):
		need.append(defs.count_words(String(i.item), int(i.qty)))
	return Words.and_list(need) if not need.is_empty() else "nothing"


static func text(k: String, defs) -> String:
	var cal: Dictionary = defs.config.calendar
	var clock: Dictionary = defs.config.clock
	match k:
		"day":
			return ("Time only moves while you let it: hold the pad to walk, or tap [b]Wait[/b] to let it run (tap again to stop). While you are at something, or have work left to carry on, the button says it instead (Hunt, Build, Craft). " +
				"Lift your thumb and the world holds still, so there is never a rush. Pushing at water, rock, or a shut door holds it still too: \"Can't go that way\".\n\n" +
				"Every real second is %s game minutes. A season is %d days; a year is %d. The clock at the top right is the game's; " +
				"the line under the date says where you are and what the air feels like.\n\n" +
				"Sleep is the one jump: it runs the night in a moment and you wake rested, or when something turns deadly.\n\n" +
				"[b]Notifications[/b] come up just over the line at the bottom of the screen, the two newest at once. The bell at that line's right end keeps the last %d; it is orange while something there is unread.\n\n" +
				"[b]Groups[/b] fold rows away under one bar: a blue one is an ordinary group, a red one holds what you can't do just now (each row says why). What you can do comes first; the red groups wait at the foot.\n\n" +
				"[b]Music[/b]: when a song starts, its title, who made it, and its licence show at the top left of the map for a few seconds.\n\n" +
				"[b]Settings[/b] (Menu → Settings): music and sound, your name drawn in green so you can find yourself at night, your helmet hidden, the number in a pen shown always or only when the pen is overgrazed, help dreams after a night's sleep, and the performance log.") % [
				_num(float(clock.game_minutes_per_real_second)), int(cal.season_days), int(cal.season_days) * 4, HUD.HISTORY_MOST]
		"needs":
			var lines := PackedStringArray(["The chips under the date are your needs, each 0 to 100. Tap one for what is affecting it and what helps.\n"])
			for id in defs.listed("needs"):
				var d: Dictionary = defs.get_def("needs", id)
				var c: Dictionary = d.change
				var how := ""
				match c.driver:
					"constant":
						how = "runs down steadily: with nothing, it empties in about %d hours" % int(c.empty_after_hours)
					"awake":
						how = "runs down while you're up (faster at night, slower by day); sleep restores it" if c.has("night") else "runs down while you're up; sleep restores it"
					"exposure":
						how = "falls when it feels colder than %d°C; clothes, walls, and fires hold it up" % int(c.comfortable_c)
					"from_bonds":
						how = "settles toward what the people and places about you give: living and working together, talk, feasts, and friends; a long time alone, and you get used to it (see Hardening)"
					"from_goal":
						how = "settles toward how near you are to what you have set your heart on"
					"from_comfort":   # 0.39 (systems/comfort.gd)
						how = "settles toward what you expect against what you have: the better off home is, the more you expect"
				var stages := PackedStringArray()
				for s in d.stages:
					stages.append(String(s.label).to_lower())
				lines.append("[b]%s[/b] %s. Stages: %s." % [d.label, how, ", ".join(stages)])
			lines.append("\nA need in its worst stage drains a hidden health score; at nothing, you die of it. Being weak (hungry, thirsty, cold) also slows your work and your walking.")
			var cc: Dictionary = Comfort.config(defs)
			if not cc.is_empty():   # 0.39: expectations
				lines.append("\n[b]Comfort[/b] is what you've come to expect. A household scraping by expects nothing; as home grows better off, everyone there wants more: a bed of their own, a roof that keeps the weather out, decent clothes, food that varies from day to day (cooked dishes count double), and, where two or more live together, a feast now and then. Wanting lowers mood, and the discontent think of living elsewhere.\n\n[b]A feast[/b]: at a lit hearth at home, Do → Here → Hold a feast, with at least %d kinds of food and about a day's food for everyone there. Everyone eats well, is glad of it for days, and thinks the better of the others." % [Comfort.FEAST_MIN_KINDS])
			return "\n".join(lines)
		"mood":
			var p: Dictionary = defs.config.person
			return ("Mood starts at %d, which is content, and moves with every need's stage, with sickness, and with small things: a good talk, a kept promise, relief after a bad spell.\n\n" + _well_words(defs) +
				"Below %d, a [b]bad spell[/b] can start. During one you can't give orders: your character looks only to food, water, warmth, and sleep, ignores promises, and comes round after a few hours with a lighter heart for a day. " +
				"The same happens to everyone else, which is where most of a village's trouble comes from.\n\n" +
				"Your own Mood sheet (tap the Mood chip) lists what's lifting you and what's weighing on you. Someone of your household, a friend, or anyone who thinks well enough of you shows theirs on their Talk sheet: their mood and what's weighing on it. " +
				"A [b]Calm[/b] cast near someone in a bad spell eases it for some hours, and the spell ends at once if their food, water, and warmth are seen to.") % [int(p.base_mood), int(p.break_below_mood)]
		"sleep":
			return ("Tap [b]Sleep[/b] when tired enough. A night is a night: you wake rested after %d hours at the least, later the more tired you went to bed and sooner in a comfortable one, %d hours at the most, or sooner if a need turns deadly. Going to bed in the evening, the Rest sheet also offers [b]Sleep until morning[/b]: you sleep on, past rested, and wake at first light. " +
				"Exhaustion drops you where you stand. In a fight that is on the spot: you lie there and can't act, foes can still strike you, and your side has to stand over you; the fight's noise won't wake you, nor can anyone shake you awake, until you've slept off the worst. The night comes once the fight is over. While the night passes, a picture of where you lie shows it going by until the sky pales at dawn. Now and then, after a night's sleep, you dream of something you've just met (a band, a trade, a sickness, the gods, and more): one page on how it goes, each once. Help dreams can be turned off in Settings.\n\nEveryone sleeps in their own bed in the hut, even with its hearth out, unless the night is too cold for that: then in a spare bed where a hearth is lit. Without a bed, by a fire. Someone else's hut is shut to you unless they'd have you: ask [b]Could I stay the night?[/b] (see Building: Doors). People sleep when it's dark and they're tired, so villages go quiet at night." + _night_words(defs)) % [int(defs.config.person.min_sleep_hours), int(defs.config.person.max_sleep_hours)] + _tired_words(defs)
		"burning":
			return ("[b]Setting a building alight[/b]: stand beside it carrying a torch (lit or not) and tap [b]Set it alight[/b] on its sheet, then again to be sure. The torch is spent. Wood and thatch burn; a building mostly of stone (a stone wall, a well, a forge) won't, and one half of stone burns slowly. Someone else's building is a crime, as stealing is: if the household sees you they think far less of you, hold it against you, and the word goes round.\n\n" +
				"[b]It takes time to catch[/b]: first it smoulders, and a smoulder is soon beaten out. Within the hour it catches; then it takes several people to put it out, and in two or three hours more it is down. Rain slows it, a storm more, snow a little.\n\n" +
				"[b]Fighting a fire[/b] comes before everything but saving your own life: everyone near (but whoever set it and their side) drops what they are doing and runs to beat at it, and the household wakes when it catches. Tap [b]Fight the fire[/b] on its sheet to beat at it yourself. Water makes it far quicker: a well or a stream close by, or water carried. Put out, it stands, the worse for it.\n\n" +
				"[b]Burned down[/b], it is a ruin. Most of what was in it is lost: the food, and most of everything else. Its sheet offers [b]Raise it again[/b], a plan over the ruin for a good part of the cost of building it afresh. A village's border is drawn again without it: a building out at the edge no longer holds the ground about it.\n\n" +
				"[b]Razing[/b]: leading a raid into someone else's village, Do offers [b]Raze the village[/b], an order to your band: everyone with a torch goes to the nearest building that will burn and sets it alight, one at a time (a raid takes a torch each from home for it). You set buildings alight by hand as ever. When the last house of theirs is down, the village is razed: its people flee, or some yield and come to live under you; now and then those who fled band together for revenge. [b]A band sworn to revenge[/b] doesn't forget: every few nights its raid is turned on the razer's village, hungry or not, and it asks that village for no tribute; any of them who sees the razer goes for them on sight, and the razer away from home near their camp is followed. If its raid gets through, it puts that village to the torch and salts its ground, and its revenge is had. Bands do the same to a village that shelters someone they bear a bitter grudge. A razed village is struck off for good: no trader calls there again. Word of it spreads: most villages fear whoever did it, and yield tribute and fealty the more easily; some think the less of them, and the razed village's friends remember.\n\n" +
				"[b]Salting the earth[/b]: [b]salt[/b] is boiled down from water at a fire (Craft). Standing in a razed village, Do offers [b]Salt its ground[/b], a measure of salt for each stretch of it. Salted ground grows nothing (no crop, no planting, nothing picked grows back) and nobody will settle there for about %d years, the salt fading only towards the end.") % [int(Salt.YEARS)]
		"light":
			return ("Nights are dark. A [b]torch[/b] lights four tiles for two hours and is spent; a [b]lantern[/b], forged from iron, lights seven tiles for ten hours on a lump of charcoal and is not. " +
				"Light one from the Do sheet, and douse it there too. A torch is also a firebrand in a fight, d4.\n\n[b]Glimmer[/b], a spell, is a cold light for six hours, borrowed from sleep.\n\n" +
				"[b]Light keeps the night off[/b]: wolves won't take anyone standing in the light after dark (a lamp or torch on its stake, a lantern on its pole, a campfire, a light carried; a hut's hearth lights only its own door), and give up on whoever reaches it. Raiders go for a store that stands in the dark, and think twice about a village whose every store is lit. Lamps and campfires lit about home make its people feel safer at night.")
		"calling":
			return ("Hold someone on the map and tap \"Call over\": if they think well enough of you they come, and if not they don't. " +
				"The sleeping, the fighting, and anyone past thirty tiles can't hear you.")
		"offers":
			return ("People who like you come over with offers: a lesson in a skill they know better, a friend asking you to teach them (see Teaching and learning), a few hours' help with the plan you're standing by, or a hand with what they're at. " +
				"They ask only when you could help, and if they hold the only seed for a sowing they hand you some. Once you agree, a little flag stands on the field or plan until it's done. " +
				"The card opens when they arrive, and its buttons wait a moment before they take a tap, so a thumb still walking can't answer it by mistake. One you missed, or that came while you slept, waits at the top of Talk. Accept and it's their promise, or yours: a hand with theirs is kept by working on it within a day, and let slide it's a broken word. If the work comes to a stop for want of something nobody can get for now (thatch in winter), the promise lapses with nothing owed. Decline and they think a little less of you; turn the same offer down three times running and they stop making it for a while.")
		"skills":
			return ("Menu → Skills lists each skill: its level, the work that uses it, what a round yields at this level and the next, and for the taught skills, who could teach you. " +
				"Levels add yield; nothing is locked behind one. Lessons are three times as fast as learning by doing.\n\n" + _curve_rule(defs) + "\n\n" +
				"[b]Beyond the daily needs[/b] (Menu → Character, and the Mood sheet): [b]Safety[/b] settles toward what you have about you, such as a bed under a roof, a lit fire at home, walls, and good health, and drops fast with danger near; [b]Esteem[/b] toward what people think of you, how many think well of you, the best you are at something, and what you have made lately; [b]Purpose[/b] toward what you live for, and working at it lifts you. Choose a purpose on the Character sheet, such as mastering a craft, finding a partner, or raising a family: getting closer to it is a quiet strength, and reaching it is a lasting lift, is told in your story, and makes your friends think the more of you. Villagers have purposes of their own. None of these is on the top bar; they show in mood.\n\n" +
				"[b]Attributes[/b] (Menu → Character): every skill leans on Strength, Dexterity, or Willpower, and each point above or below 10 makes that work a little faster or slower. They grow with use: the work that leans on one, and everyday life (a heavy pack builds Strength, rough ground Dexterity, keeping at it while hungry, cold, or tired Willpower). Weeks of steady use raise one a point, to 16 at most; a point above 10 wanes when it goes unused, and from 50, Strength and Dexterity fall with age. Willpower keeps bad spells at bay.")
		"fire":
			return ("A campfire or a hut's hearth burns firewood, a hearth more slowly than a campfire. " +
				"It warms everyone within %d tiles, and cooks. Out of fuel, it goes out: \"The fire has gone out\".\n\n" +
				"Stand beside one and Do → Add firewood. Firewood is what fires burn; charcoal is for smelting and lanterns. With none in your pack, it comes straight from a store of home or a pile beside you. A forge, a smelter, or an infirmary keeps a store of firewood for its own fire: put some in, and its fire is fed from there. Housemates keep the home fire fed from the woodpile. At night, lit fires glow on the map.\n\n" +
				"A hut's walls keep warmth in; a deep winter night needs walls, clothes, [i]and[/i] a lit hearth.\n\n" +
				"[b]Standing torches[/b] (Build) light the ground about them; a log keeps one lit %d hours, and a household keeps those at home lit while the woodpile can spare it. A village with food, firewood, and beds enough puts up lights of its own, by its stores first: torches, or lanterns if it has a smith, a caster, or an oaksinger who can make them and keep them lit." +
				_lantern_words(defs)) % [int(defs.config.person.warm_radius), _torch_hours(defs)]
		"food":
			return ("[b]Eat[/b] and [b]Drink[/b] use what's in a store you're standing beside first, then what you carry, the food soonest to spoil first; a stream or reeds beside you are drunk from directly.\n\n" +
				"Food spoils: faster warm and in the damp, slower cold and under a roof, and a store keeps it a little better. The pack and storage sheets say [i]fresh[/i], [i]going off[/i], [i]nearly rotten[/i]. Dried food keeps for months.\n\n" +
				"Raw meat spoils in a day and a half; dry it on a rack. Berries and mushrooms can be dried too, before winter. Nothing dries in spring: it's too wet.\n\n" +
				"[b]Raw meat isn't eaten[/b]: cook it at a lit fire, dry it, or smoke it first; Eat passes it by and says so. Raw fish is eaten as it is.\n\n" +
				"[b]Salting[/b]: raw meat or fish packed in salt (Craft, anywhere, any season: one salt packs six) keeps longest of all: salted fish about three years, salted meat a year and a half.\n\n" +
				"[b]Counted once[/b]: barley is food for people and feed for hens. What the herd will eat until it can graze again is the herd's, and the people's days of food leave it out; the store sheet says how much that is.\n\n" +
				"[b]A home's food is one figure[/b]: every store in every hut counted together, against everyone who lives there. That's what a store's sheet and the Food sheet say, and what people go by when they decide whether there's enough to stay, to raid, or to send food to neighbours.") + _vermin_words(defs)
		"seasons":
			return ("Spring, summer, autumn, winter, %d days each. Berries, mushrooms, and roots come in their seasons and are gone in winter; so is small game. Hazelnuts are gathered in the woods only in autumn, and they keep through the winter. " +
				"Thatch is cut in the warm months. The air swings through the day (coldest before dawn, warmest mid-afternoon) and through the year.\n\n" +
				"[b]Winter is what you prepare for.[/b] An unprepared household dies of it. Lay in dried food, a season and a half of it for everyone, firewood for every fire, and clothes for everyone. " +
				"Your housemates do the same in autumn.\n\n" +
				"[b]Weather[/b]: some days are wet, more in autumn and spring, fewest in summer, and wet days come in spells. What falls is snow only while the air is below %d°C, else rain: a cold spring dawn's snow turns to rain as the day warms, and back again as it cools. Rain makes it feel colder out in it, and a storm or snow more so; a roof keeps it off entirely, a reed cape some of it, and a hide cloak a little. Out in a storm you are soon [b]drenched[/b]: wet through, it feels colder still and warmth comes back slowly until you dry off under a roof, sooner by a fire. How you are shows on its own row under the weather: Damp or Drenched, a sickness, an injury still healing, a ward, a light carried; green is good, orange bad, red grave, and blue neither. Tap the row for your health. Rain (not snow) waters the fields: a field rained on needs no tending for %d days. Rain also spoils what's left out faster. %d dry days in a row in summer is a drought: a field then wants tending every %d days. The status line names the day's weather.\n\n" +
				"[b]Where in the world[/b]: the lands of the far north and south are cold, with long hard winters, more snow, and droughts rare. In a world five lands deep the middle row is hot and dry: winters are mild, summers hot, and droughts common, in spring as well as summer. The lands between are temperate, as described above, and the gentlest place to begin.") % [int(cal.season_days),
				roundi(float(defs.config.climate.weather.snow_below_c)), Farming.RAIN_DAYS, int(defs.config.climate.weather.drought_days), int(defs.config.climate.weather.drought_tend_days)] + _years_words(defs)
		"sickness":
			var lines := PackedStringArray(["Sicknesses that walk the land:\n"])
			for id in defs.listed("diseases"):
				var d: Dictionary = defs.get_def("diseases", id)
				var c: Dictionary = d.catch
				if float(c.base_per_day) + float(c.cold_per_day) + float(c.hungry_per_day) + float(c.contact_per_day) <= 0.0:
					continue   # (0.46: poisoning is never caught: see Remedies and poison)
				var how := PackedStringArray()
				if float(c.cold_per_day) > 0.0:
					how.append("the cold")
				if float(c.hungry_per_day) > 0.0:
					how.append("hunger")
				if bool(d.get("contagious", false)):
					how.append("someone who has it")
				if float(c.get("animals_per_day", 0.0)) > 0.0:
					how.append("beasts kept close")
				if float(c.get("outside_per_meeting", 0.0)) > 0.0:
					how.append("travellers")
				var stages := PackedStringArray()
				for s in d.stages:
					stages.append(String(s.label).to_lower())
				var kills := false
				for s in d.stages:
					if float(s.get("effects", {}).get("kills_after_days", 0.0)) > 0.0:
						kills = true
				lines.append("[b]%s[/b]: from %s. Stages: %s.%s Treat it within %d days." % [d.label, Words.and_list(how) if not how.is_empty() else "bad luck", Words.and_list(Array(stages)),
						" The last stage can kill." if kills else " Never kills.", int(d.treat_within_days)])
			lines.append("\nTreated in time (by someone who knows medicine: no spell cures a sickness), the stage you're in is the last and it can't kill. Left, it runs its course, and a deadly stage may well kill. " +
				"Some stages may break on their own, and [b]rest abed helps, work hurts[/b]: the more of the day you lie in your bed or on an infirmary's floor, the likelier it breaks; cold or hungry, the less. " +
				"The HP chip reads the stage while you're sick; tap it for what helps. Households look after their own sick; ask a healer with \"Ask for treatment\". Past the window, a remedy still shortens the odds (see Remedies and poison). Each sickness's page in the Almanac says how it is treated.")
			lines.append("\n[b]Who needs you[/b]: Talk → Need you lists who could use a hand that you could actually help (treat, dose, feed, warm, stand by), the most urgent first, a few households at most; the others you know of are counted in one line under them. It reads the sick, the hurt, the hungry, and cold, anyone out of sorts, households short of food or firewood, a place with a band camped near. Green is something you could do now; red is someone who may die. You know of your household, friends, and kin, anyone in sight, anyone who thinks well of you, and what you've been told. " +
				"Medicine lets you notice more: the first signs in anyone you know of, and the sick further off; as it grows, how long is left to treat, who is at risk before it shows, and whether it will kill. Names of those you could help are drawn on the map in ember, with a +.")
			var cg: Dictionary = defs.config.contagion
			lines.append("\n[b]How sickness travels[/b]: along real contact. Sleeping under one roof most of all, then living in the same home, a partner, parent, child, or friend sitting with the sick, whoever nurses them, and anyone they meet that day. Winter, when everyone is indoors, spreads it most. A first case comes now and then of itself, more in a crowded home, and from travellers and traders; a household with many beasts kept close sees the flux. So a small household rarely sees an outbreak, and busy villages that trade see one now and then, moving house to house and village to village.")
			lines.append("\n[b]Who it takes[/b]: the very young and the old catch it more, sink faster, and pull through less. The hungry and the cold catch it more too. Once over a cough or the flux a body resists it for a season or so; the fever and the sweating sickness, for life.")
			lines.append("\n[b]Healers matter[/b]: a healer sees to only a few sick a day, more with skill; an outbreak swamps a lone healer, and whoever is left over goes untreated. Treated, a case passes on less. An infirmary at home keeps the laid-up apart and helps them mend.")
			lines.append("\n[b]Going to be healed[/b]: a chill, a cough, or the gripe yields to anyone who knows some medicine. The fever, the flux, the sweating sickness, poison, and broken bones take a practised healer: Medicine %d. " % int(defs.get_def("diseases", "fever").get("medicine", 1)) +
				"Someone nobody at home can treat sets out for a healer they've heard of, if they can be there in time, and stays until they're well. So can you: a healer of another village asks some coin. Short of it, one who is caring, or thinks well of you, lets you owe it (pay them from Talk); a greedy one sends you home. " +
				"An arm or leg that set wrong is mended by whoever can cast Knit. Healers go out too, to villages where they hear of sick people nobody can treat, and those who live for it brew more than they need, to sell.")
			lines.append("\n[b]Keeping apart[/b]: a household whose healer has Medicine %d, or that has an infirmary, keeps its sick apart: they pass it on far less, and are lonely for it. You can keep yourself apart from the Health sheet, and ask someone else to from Talk. [b]Keeping away[/b]: the Health sheet can keep you away from the sick at home for three days: far less likely to catch it, and it weighs on you. The timid keep away by nature; but a partner, parent, child, or friend comes to the sickbed whatever, so bonds carry sickness where fear would keep it out." % int(cg.apart_medicine))
			return "\n".join(lines)
		"hardening":
			return ("A body gets used to what it lives with. A day with a couple of hours or more spent hungry, thirsty, tired, or chilled makes that need run down a little slower, up to a point. " +
				"Days with none of it let it fade back. The need's sheet says \"Hardened to it\" when it applies.\n\n" +
				"[b]Loneliness[/b] hardens too, more slowly: after a season or two alone, being alone weighs on you only a little, and time among people undoes it. The solitary get used to it sooner, and start part of the way there. " +
				"A hermit has quiet, but not the help, lessons, news, and safety that come from living among others.")
		"pad":
			return ("Hold the pad to walk that way; roll your thumb to turn. A tap is one step. Tap the middle of the pad for a map of the whole land: the places named, the people in sight, and you blinking (tap again to close). On it, grey squares are ruins you've found, paler once searched out: zoom in for their names, or tap one for the searches left; a ? is one you've heard of (a rust ? is a tale of ore); a small rust diamond is ore you've seen; a red cross, a hidden cache a map showed you. Hold to place a flag with a note; tap a flag to read it. Pinch, double-tap or + and − to zoom; drag to look about. Touching the pad ends a Wait or Work toggle. " +
				"Walking is %d seconds a tile, slower through woods and fords; the village is a good walk away.\n\nThe view stays on you. The magnifier at the top, beside Menu, switches between near and far. " +
				"Tap a person or an animal to deal with them; [b]hold[/b] a tile to look at it from where you stand (what the ground gives, what stands there, who that is).") % int(clock.tile_walk_seconds)
		"do":
			return ("A wooden button does the thing it says; a pale one with a [b]›[/b] at its end opens another page (a person, the pack, the chores). A button that asks for a second tap (\"Tap again\") glows light blue until you tap it again or leave it, when it goes back to what it was. A button with a folded corner can be held to read more about it, and a picture in a square (what someone wears or holds, what a store keeps, what the ground gives), a row with a bar (an attribute, regard, a need) or a rounded word (what someone is about, what weighs on a mood) can be tapped for the whole of it.\n\n[b]Do[/b] has tabs: [b]Here[/b] (what the spot offers: gathering, the field, the herd, the fire, a plan, light), [b]Craft[/b] (what you can make from your pack at the station beside you), [b]Cast[/b] (once you know magic) and [b]Build[/b] (plan a building). The tabs sit in a bar at the foot of the sheet, just above Close, each a picture beside its word, and the bar stays where it is as you move between them. A tab with nothing in it for you is greyed; tap it to hear why. Do opens on Here (on Craft when the spot offers nothing), and after that on the tab you last used. Talk, Skills, Pack, News, Stance, and Realm have the same bar. In each, what you can do now is listed under its skill; what you can't yet is folded with the reason, so you can see what to go and get, do or wait for. A row says it all on the button: a picture, what it is, how long, and its numbers (a weapon's reach and blow, a cloak's warmth and armour, what food gives), an arrow by a number when it is better or worse than what you have, a loss in red and a gain in green. Short of something it needs, a row shows every input: what you lack in red, what you have in green. Build folds what can't be built three ways: not enough materials (you can still lay the plan out), can't build here, and don't know how yet. Craft folds what you don't know how to make the same way, and what is made at a loom, a forge, or a fire you aren't beside under [b]Can't do here[/b]. The [b]filter[/b] at the top of each tab cuts it down to the rows that say what you type, folded ones too, and stays with you from tab to tab until you close the sheet.\n\n" +
				"Work runs while time runs: tap it, then tap the button on the left (it reads what you're doing; tap again to stop). Repeat keeps going round by round until something runs out. " +
				"How fast you work follows how you are as you go: tired, hungry, or cold, what's left of the round takes longer; warm and rested again, it goes quicker, and what you'd already done is kept. " +
				"Yield rises with skill, and skill grows by doing. Skills go to 100. Gathering (berries and thatch, snares, fish, wood, stone, and ore) follows a curve: little at the start, steep through the middle levels, flat toward the top (see Skills); a Do row says what a round gives in your hands. Foraging and hunting come quickly at first and ever more slowly toward mastery. Harvests, and what is made by the batch, rise more gently, and each level past 20 counts for less.\n\n" +
				"[b]The chore board[/b]: tap a hut for its household's board. [b]Now[/b]: what wants doing this moment (the fields, the animals, a fire running low), and who is at it. [b]Later[/b]: what comes up next and when, with who did it last. Then what the household is seeing to and who's on it, and the table. See to on a line opens its page: [b]I'll see to it[/b] makes it yours (a flag on the map and the land map marks where; your housemates leave it to you) until it's done, you give it up, or a day goes by; or ask a housemate within call to take it on. A grave to dig says where the burial ground lies. Tap a field for its own line.\n\n" +
				"[b]The village's project[/b]: once the chores are done, a village works at what it's weakest in: more food laid by, a new kind of building, another field, or wealth. Wealth sends a band to search a ruin, or a caravan to sell goods. A building nobody there knows how to make, or a craft nobody knows, sends someone off to find a teacher. The board says what it is. Every chore comes first. Heading your own village, you choose its project from the board, or have none; your village never sends bands of its own: those are yours to lead.\n\n" +
				"[b]Sharing the work[/b]: a job someone takes on is theirs, and the others join in by how much is left to do; your own work counts. Asked to help (Talk → Help me with...), a friend or housemate joins what you're at: a building, or a gathering (what they gather comes to you). Leading a band, the same row asks them to join it (see Your own band).")
		"pack":
			return ("[b]Pack[/b] shows what you carry, against what you can lift (%s kg at Strength 10), and, beside a hut or a store, what's in it. " +
				"Tap Store or Take for one; [b]hold[/b] either to choose how many (Take starts at as many as your pack has room for, and All takes the lot). [b]Take all[/b] at the top of a store or a pile takes everything in it that is yours into your pack, as much as it can carry; what doesn't fit stays, and you are told how much came. A handcart counts its carrying as you take it up, so a full pack can still take the cart. With nowhere to keep things, the button is [b]Drop[/b]: a pile where you stand, shown on the map, gone when you take it all back. [b]Into a fight with a handcart, a sumpter pack, or a pikau pack[/b], you set it down on a pile where you stand, with whatever is too heavy to carry without it, and take it up again when you next step beside it. [b]Tidying[/b]: a pile left lying half a day in a village is carried into that place's stores by its household and its visitors, who never keep any of it. A pile beside a building plan is left for the building. [b]Weather[/b]: a pile left out more than two days starts to go: anything not of iron or stone (and not food, which rots its own way) is lost a little each day, so a lone pole lasts about a season and a heap is mostly gone in two. Iron, stone, and things made from them keep. You can do the same (Do → Tidy into the stores beside the pile, then Put in what you tidied beside one of that place's stores). [b]Burning[/b]: beside a lit fire, Do → Here offers to burn any writing you carry (a written plan, a poisoner's notes) so nobody else comes by it; what you learned from it you keep.\n\n" +
				"The pictures at the top are what you'd fight with (its damage in the corner), what you're wearing (the total warmth over them) and any spare clothing, and a tap on a picture says what it is, to the exact number. " +
				"[b]Reading a picture[/b]: a [color=#2f8a1f]green glow[/color] round its frame is a good thing, a [color=#5a3fd0]blue-violet glow[/color] a fine one, no glow plain. Along the bottom, a [b]shield[/b] for each point of armour it gives (a shield's block the same), and a [b]flame[/b] for about %s warmth, shields first. " +
				"The game uses the best weapon you carry and, for each place, the warmest clothing, unless you choose: Pack & Storage's Carried rows have Equip on each piece you could wear or hold, and its Equipped fold (closed until you open it) has Unequip on each, which puts the piece back in the pack and leaves the place bare or the hand empty until you equip something. Equipped shows every place there is, an empty one as a grey outline of what goes there: tap it to see what could go in it and how each is made. A gathered tile is picked clean for a while, then regrows. A store in someone else's village is theirs: taking from it is stealing (the sheet says so in red, and asks before it does anything), and Eat and Drink leave it alone. A handcart carries four times as much, and slows you by how full it is: full, half pace. The Pack shows the cart with how full it is, and beside it, in red, what the load takes off your pace. The cart or pack you're using sits in Equipped's Transport place, not under Carried; its row puts it down.") % [_num(float(defs.config.person.carry_weight)), _num(GearMarks.FLAME_WARMTH)] + _pouch_words(defs) + _belt_words(defs) + _chest_words(defs)
		"travel":   # 0.62 (sim/systems/tents.gd, rafts.gd)
			return _travel_words(defs)
		"exploring":   # 0.40 (sim/systems/explore.gd)
			return ("[b]The map fills in as you walk.[/b] Tap the pad's middle for the map: it shows only the land your household has seen, with blank parchment over the rest. Zoomed out, you take in more as you walk. The buildings of every village you know are on it. From beside the fallen watchtower you see much further.\n\n" +
				"[b]Flags[/b]: hold a spot on the map to plant a flag there with a few words of your own (\"Left raft here\"). It shows on the map and on the land itself, a small pennant with its note. Tap a flag on the map to read it or take it away. Flags are your character's own, like what they've explored: a new character starts with none of the last one's. Say yes to help someone (a hand with their plan, someone sick, or hurt, a village's service or its call to arms, work you were given) and a flag goes up there by itself saying what and for whom, with an arrow at the screen's edge while it's out of sight; it comes down once the word is kept or let go.\n\n" +
				"[b]Sites[/b] stand in the wilds, far from the villages: an abandoned farmstead, a hunters' lodge, an old mill, a fallen watchtower, a healer's hut, a mason's ruin deep in the south, a cave, and older ruins. Each is searched from Do, a few searches before it's picked over; the further off, the more it holds. They hold the plans for buildings you can't build otherwise, such as storehouses, granaries, a smokehouse, or an infirmary: the last search turns up the site's plan if none has come yet. Also coin, seed, iron, old arms, and spell scrolls, worth a great deal to a mage or a trader; and danger: a floor that gives way, a wall that falls, one of the old dead woken. Go armed, go fed, and tell someone where you're going.\n\n" +
				"[b]Finding the villages.[/b] People know the way to the villages nearest their own, the ones they trade with, and wherever they have been, and they pass it on. Ask what's new and they tell you roughly where one is: it goes on your map as a faint name and a ? in a house shape until you've seen it, and its row in Menu → Realm shows which way and how far. A band of yours can go only where you, somebody at home, or one of the band knows the way.\n\n[b]Word points the way.[/b] People know the sites near their homes and talk of them like any other news: your housemates of the ones near home, each village of those near it, and traders of the ones by their road. Talk → Ask what's new. A site you've heard of is a ? on the map until you find it; one you've seen is a grey square, faded once it's searched out; zoomed in, the map names it with the searches it has left, and a tap on the square says the same. Now and then a village's head, if curious or ambitious, takes a band to look into one. Not every tale is true: now and then a village talks of a ruin that isn't there, and many tales of ore in the ground (a rust ?) are false. Someone good with people may see through a false one as it's told, and doesn't take it in, and nobody believes one about land they know, from walking it or from a map on their village's watchtower, where there's nothing of the kind: posting a map ends the false tales it shows up. Otherwise nobody can tell which until someone goes and looks, you or a band (Band → Explore lists them with a ?): when you see the spot and there's nothing, the tale is dropped; when the ore is there, home knows of it, and your housemates can dig it even far from home.\n\n" +
				"[b]Prospectors.[/b] A village with a smith and no ore near now and then sends someone to look into a tale of ore, and word of what they found travels. Your household goes only if you send it: Talk → Band → Prospect.\n\n" +
				"[b]Work parties.[/b] A smithing village short of stone or ore sends three to five of its people with handcarts to far rock, the nearest ore, or a silver vein; they camp a day and a night and come home laden. Lead one yourself, or join one: beside its leader, Talk → Join their work party. A village with more to sell than a handcart holds sends one to bridge a stream that keeps its oxcarts from another village. You can lead that too: Talk → Band → Work party, with someone along who can build a bridge.\n\n" +
				_explorer_words(defs) + "[b]The land is wide[/b]: %d by %d tiles, about a day and a half's walk end to end, with %d villages, each of its own kind: farmers on the open meadows, smiths (often dwarves) by the ore at a hill's foot, weavers, and fishers by a mere, hunters (often elves) in the woods, herders on the high meadows, a village of mercenaries (often orcs), healers, traders, a few wise folk. Rock hills stand with ore at their feet, meres lie among reed beds, rivers run with a ford every so often, and roads join the villages and go out to the east and south gates, where the wider world comes in. [b]A new world's land is made from its seed[/b]: every seed its own hills, waters, woods, villages, and people, kept with the world for ever." % [
					int(defs.config.get("mapgen", {}).get("size", [768, 640])[0]), int(defs.config.get("mapgen", {}).get("size", [768, 640])[1]), int(defs.config.get("mapgen", {}).get("villages", 10)) + 2])   # 0.97: every place a village (the made map's first village and the hermit's among them)
		"gathering":
			var lines := PackedStringArray(["Stand on or beside the right ground:\n"])
			for pid in defs.listed("processes"):
				var d: Dictionary = defs.get_def("processes", pid)
				if d.kind != "gather" or d.has("snare"):   # (0.96: the snares have their own words below)
					continue
				var req: Dictionary = d.get("requires", {})
				var outs := PackedStringArray()
				for o in d.outputs:
					outs.append(defs.count_words(String(o.item), int(o.qty)))
				var when := ""
				if req.has("season"):
					when = " (%s)" % Words.and_list(Array(req.season))
				var tool := ""
				if Tools.ranged(d):   # 0.96: a sling or a bow in hand
					tool = ", with a sling or a bow in hand"
				elif Tools.needs_tool(defs, d):   # 0.54.2: which will do
					tool = ", with %s" % Tools.words(defs, Tools.needed(defs, d))
				elif not d.get("tools", {}).is_empty():   # 0.64: what makes it quicker (a fishing rod)
					tool = ", quicker with %s" % Tools.words(defs, d.tools)
				if d.has("aided_by") and float(d.aided_by.get("yield_mult", 1.0)) > 1.0 and not defs.get_def("items", String(d.aided_by.item)).has("weapon"):   # 1.1: a net brings in more
					tool += ", more with %s" % Tools.an(defs, String(d.aided_by.item))
				if outs.is_empty():   # a search or a drill: told of on its own page
					continue
				lines.append("[b]%s[/b]: %s a round%s%s%s." % [d.label, Words.and_list(Array(outs)), when, (" on " + String(req.get("terrain_tag", ""))) if req.has("terrain_tag") else "", tool])
			lines.append("\n" + _curve_rule(defs) + _pelt_words(defs))
			lines.append("\n[b]The land takes after its people[/b]. Woundwort and dye plants spread where they're picked with care, and crowd out roots and mushrooms; pick them bare and they're gone. Cut the reeds bare and there are fewer fish. Berry bushes come up along the edges of fields. Mushrooms like a little magic in the ground, and die back where there's too much. Long-press a tile to see what's become of it.")   # 1.6 (land_shows_kind; systems/gone_wild.gd)
			lines.append(_snare_words(defs) + " [b]Game you can see[/b] is a hunt (tap it, Hunt; see Fighting): deer and rabbits on the meadows from spring to autumn, a wild boar in the woods in summer and autumn. Everything runs from someone walking near (from someone standing still only when they're close), and lets a practised hunter nearer before it bolts, so stand still and use a sling or a bow: a rabbit falls to one stone that hits, and a deer takes a few. [b]Shots can miss[/b] (see Fighting): a small quick rabbit far off is a hard shot for a beginner, a deer or a boar easier, and every tile nearer helps, so the hunter who gets close gets the likely shot. A boar is another matter: it runs from you like a deer, but hurt it and it charges whoever hurt it, at a run, from as far as a bow reaches: it gores, runs on past, and wheels round to come again if it's hurt again. Cornered, or set on from beside it, it stands and fights. It takes many arrows or stones, so expect to be gored: go practised, or with friends, since it won't charge three of you together, nor into a settlement or by a fire. In winter the small game has gone to ground. The picked-clean spot regrows after days.\n\n[b]Game loose at home[/b]: a rabbit or a deer on a village's ground goes on the household's chore board, to hunt before it gets at the crops. It's yours to take too.\n\n[b]Ruins[/b]: a few tumbled walls stand out in the wilds, far from the villages. Stand in or beside one and Do offers to search it, a few times before it's picked over: old coin, something finely made, a spell in faded writing (yours at its price, if you know magic), nothing at all, or one of the old dead, woken. Go armed.")
			var lc: Dictionary = defs.config.get("margin", {}).get("land", {})
			if not lc.is_empty():   # 0.50: the land feels its numbers (sim/systems/land.gd)
				lines.append("\n[b]The land remembers[/b]: berries, mushrooms, roots, game, fish, wood, thatch, and hay all come from the living land, and it feels how hard it is worked. Each stretch of it remembers what has been taken from it, and forgets over a month or so, wood longer. A light hand barely tells, but take from a square about what it can bear and a round there gives half what fresh ground would; work it harder and it gives almost nothing. Three people hardly touch the land about home; a big village draws it down and must go further for it, farm more, or go short. Everyone's taking counts wherever it is, and a long walk to better ground costs a long day. Hold a tile to see how worked the ground about it is. Stone and ore are another matter: a quarried rock is rubble for good.")
			lines.append(_plantings_words(defs).substr(1))   # 0.54: saplings and cuttings
			var swc: Dictionary = Sward.cfg(defs)
			if not swc.is_empty() and String(swc.take) != "":   # 0.68: fescue seed (see Livestock)
				var td: Dictionary = defs.get_def("processes", String(swc.take))
				lines.append("[b]%s[/b]: %s a round, on any meadow (%s). Sow it in a pen for hay of your own (see Livestock)." % [td.label,
						defs.count_words(String(td.outputs[0].item), int(td.outputs[0].qty)), Words.and_list(Array(td.get("requires", {}).get("season", [])))])
			lines.append(_wild_words(defs))   # 0.57: rabbits and deer on the land
			return "\n".join(lines)
		"founding":   # 0.83: striking out (sim/systems/strikeout.gd)
			var SO = load("res://sim/systems/strikeout.gd")
			return ("[b]Striking out[/b]: you can leave your village and found one of your own, out where no village is. Pick a spot out of every village's reach: outside every village's ground and its border (its influence, which grows with its draw). Make a life there: a roof you sleep under (a hut is a roof and a store in one), a fire, a store with food in it, a field.

" +
				"[b]Its draw[/b]: the place where you sleep has a draw of its own, counted the way a village's is (see Borders and draw) from everything you've built within %d tiles of where you sleep: the people who sleep there, the kinds of building, what they and their stores are worth (not what you carry), the days of food in its stores, and its fields and plantings. It must be a start first: you sleep under a roof of your own there (a tent, a lean-to, or a hut) and a store there has food in it. A tent or a lean-to with a fire isn't enough, nor a hut and a fire alone; a roof, a fire, some food laid by, and a field or a drying rack is. At %d you're asked, as you wake from a night there, whether to make it a village.

" +
				"[b]Founding it[/b]: give it a name (one is suggested; Suggest another for more), then Found it, and it is a village from that day: you head it and it's your home. What you built about the spot is its ground, and anyone who already sleeps there lives there too. Not yet puts the asking off for %d days, and while the place draws enough Realm has a row, Found a village here, to do it any time.

" +
				"[b]What it suits[/b]: the card says what kind of village the spot suits, from the land about it: a smithing village by rock and ore, a trading or fishing village on a river bank, a weaving village by reed beds, a hunting village deep in the forest, and a farming or herding village on open meadow. It's only a hint: found whatever village you like there.

" +
				"[b]Founding together[/b]: a wildling band camped beside your spot (its ground touching yours) makes one village with it, not two. Its camp and its people count in the draw with yours, and everyone there is a founder. Who heads it is chosen as any village chooses: by how the founders think of one another. If that's you, you're asked as above. If it's one of them, it's theirs to found: they decide within a few days, whether or not you're there, and then ask you to join it or stay where you live (a petition at the top of Talk; left unanswered, you stay). Joining makes it your home as one of its founders, with a bed there. If you say Not yet, the next of them in that order may found it instead, and asks you the same. You need only have slept there once to have helped. Animals of your old home that you've brought onto its ground become the new village's. A band beside your spot doesn't settle on its own.

" +
				"[b]What you leave[/b]: your old village carries on without you. If you headed it, it chooses a new head. Your partner and children stay there until they choose to follow: ask them to move in with you, and people weighing a move may come of their own accord.

" +
				_settle_words() +
				"[b]Like any other village[/b]: traders call there, other heads make pacts with it and you with them, it draws and its border grows, the storyteller sends trouble its way, and its chore board, its graves, and its name on the map are its own. Villagers strike out too: crowded villages send groups out to found villages of their own (see New characters).") % [
				int(SO.RADIUS), int(SO.FOUND_DRAW), int(SO.ASK_REST_DAYS)]
		"villages":   # 0.54: themed villages (sim/systems/bent.gd)
			return _villages_words(defs)
		"gods":   # 0.81: the six gods (sim/systems/gods.gd)
			return _gods_words(defs)
		"faith":   # 0.60: the day of prayer (sim/systems/worship.gd)
			return _faith_words(defs)
		"aims":   # 0.54: life aims (sim/systems/purpose.gd), with the themes'
			return _aims_words(defs)
		"nature":   # 0.54.2: the player's nature, earned (sim/systems/nature.gd)
			return nature_words(defs, true)
		"household":   # 0.50: pulling your weight (sim/systems/share.gd)
			var sc: Dictionary = defs.config.get("margin", {}).get("share", {})
			return ("A household's stores are the household's, and its people notice who keeps them full. Everyone's work for the house is tallied, roughly, over the last week or so: gathering, the fields, the animals, building, and mending, feeding the fires, making things. What can be expected of someone depends only on what they can do: nothing of the old past %d or anyone in a bad spell, less of the sick and the hurt, and a day away on the household's business (a call on a friend, a trade) or out with a band, and the walk home after, doesn't count against anyone.\n\n" +
				"[b]Your share[/b] is the household's work shared out by what can be expected of each. In a house of two, doing anything at all is enough; the bigger the house, the more of a fair share is wanted. Well below it, you're [b]idle[/b]: each housemate thinks a little less of you every day you are. After %d idle days one of them asks you to do your share; after %d, if the household thinks little of you, you lose your place at their table and your bed, and must ask to move in somewhere else or strike out on your own. Work again and the idle days count back down. Well above your share, you [b]carry the house[/b] and are thought the better of for it.\n\n" +
				"It's the same for everyone: a lazy villager is grumbled at, asked, and turned out like anyone. The Character and Mood sheets say what your housemates think of your work, and a hut's chore board who carries the house and who has been idle.\n\n" +
				"[b]Home's ground[/b]: the map shows your home's ground as a faint dashed line with its name (and on the land map, a pale patch). Every other village you have found has its ground drawn too, a line in a colour of its own; the land map shades each village's ground in its colour as well. Where two villages meet, you see both lines. It grows as you build: anything put up within %d tiles of its edge is taken in, a tile around it, and what that takes in reaches on, so the ground follows the household wherever it builds; taken down, it shrinks back. Graves, dropped piles, young trees, tents, and rafts don't count, and it never runs into another village's ground. Every village's ground grows the same way. What stands on it is home's: its stores, its fires, its beds, and what raiders come for.") % [
				int(sc.get("old_to", 80)), int(sc.get("ask_after", 3)), int(sc.get("turn_out_after", 12)), int(load("res://sim/systems/places.gd").GROW_GAP)]
		"cooking":
			return ("At a lit fire: stew from mushrooms, roots, and water; porridge from barley and water; cook fish, raw meat, and eggs. %s On a drying rack: dry berries, mushrooms, and meat so they keep for months. [b]Batches[/b]: cooking, drying, and smoking each take up to four at a time; fewer take less time. " % _cooked_words(defs) +
				"A spear is hardened at a fire too.\n\nCooked food is worth more than its parts, and the cooking skill grows by doing.\n\n[b]Eating[/b]: Eat takes whatever will spoil soonest first, from your pack and any store of yours you stand beside together, so the nearly rotten goes before the fresh; what is for the need comes before anything else (water, not stew, when thirsty; food, not milk, when hungry).")
		"building":
			var lines := PackedStringArray(["Do → Plan a building, then tap where it stands (its top-left corner). A plan holds the materials you bring and the hours of work; friends can help with it.\n"])
			for id in defs.listed("structures"):
				var d: Dictionary = defs.get_def("structures", id)
				if not d.has("build") or bool(d.get("grave", false)):   # 0.45: graves are raised over the dead (Death and succession)
					continue
				var need := PackedStringArray()
				for i in d.build.inputs:
					need.append(defs.count_words(String(i.item), int(i.qty)))
				var plan_words := ""
				if bool(d.build.get("plan", false)):
					plan_words = " Its plan must be learned; construction %d to build it." % int(d.build.get("min_level", 0))
				var what := Buildings.purpose(defs, id)   # 0.40
				var lh: float = float(d.build.labour_hours)   # (0.54: half an hour said as such, not "0 hours")
				var hours_w := ("%d hours" % int(lh)) if lh >= 1.0 else ("%d minutes" % roundi(lh * 60.0))
				var planting := ""
				if d.has("grows"):   # 0.54 (systems/saplings.gd)
					planting = " On %s, in %s only; %s in %d days." % [_or_words(defs, d.build.get("on", [])), Words.or_list(PackedStringArray(d.build.get("seasons", []))),
							String(defs.get_def("terrain", String(d.grows.into)).get("label", "grown")).to_lower(), int(d.grows.days)]
					if d.grows.has("tending"):   # 0.54.1
						planting += " Tend it every %d days for its first %d days, or it grows slowly and may wither." % [int(d.grows.tending.every_days), int(d.grows.tending.until_days)]
				lines.append("[b]%s[/b]: %s; %s.%s%s%s" % [d.label, Words.and_list(Array(need)) if not need.is_empty() else "no materials", hours_w, plan_words, (" " + what) if what != "" else "", planting])
			lines.append("\nA hut gives walls, a hearth, beds, and a store. Your household brings the materials for a plan at home from the stores, or from the land about home in season. A plan whose materials can't be had (thatch in winter, stone with no rock near) waits, and one that waits %d days is given up, what was brought for it put back in the stores (not a plan you laid)." % Supply.GIVE_UP_DAYS)
			lines.append("\n[b]Thanks[/b]: build for a household you don't live in and, once it stands, everyone there thinks the better of you by your own part in it, whoever finishes it; the materials you brought count as work too. A day's work on their granary earns far more than the last few minutes of a field.")
			lines.append("\n[b]Travellers[/b]: tap a hut (its settings are under the chore board), a store or a well to open it to travellers. [b]Guests may sleep here[/b]: a trader, wanderer, or passer-by stopping at your home takes a spare bed rather than the ground. [b]Passers-by may eat and drink from it[/b]: a hungry or thirsty traveller eats from that store before their own pack (keep the good food in a store you don't share). [b]Passers-by may draw water[/b] at a well. Each night, meal, or drink makes them think the better of you and your household; a trader takes it home, so their town's traders come oftener and deal more kindly, and a villager's household hears of it. All off until you open them. [b]Only whoever heads the village sets them[/b] (or stands in for the head while they're away): living somewhere you don't head, you see them but can't change them.")
			lines.append("\n[b]Doors[/b]: a hut, stone house, or lean-to is the home of whoever lives in it, and its door is shut to everyone else. You can't walk into one that isn't yours, or sleep in it, unless they'd have you: someone of that household thinks well of you or is your friend, or you asked one of them [b]Could I stay the night?[/b] (Talk) and they said yes, or the hut is left open to travellers. Asked in, their doors are open to you until noon. Somewhere nobody lives any more is open to anyone. You can always walk out, and sleep outside beside it. Hold a hut, or tap it, to see whether its door is open to you and why. The same goes for everyone: a traveller sleeps in your hut only if you've left it open to guests, or you think well of them.")
			lines.append(_paths_words(defs))   # 0.53
			lines.append("\n[b]Plans[/b]: some buildings can only be built by someone who knows how. Learn a plan four ways: ask someone who knows it to show you (Talk, once they think well of you); study one that stands (Do, beside it, with enough construction); read a written plan (Do), which ruins sometimes hold and some far traders carry, and which reading uses up; or be given one. The Build tab shows only the plans you know, and folds away those you haven't the skill for yet. Nobody is born knowing how a forge is built: it is a smith's to show.")
			# 0.47: wear, mending, ruin and clearing (systems/wear.gd)
			lines.append("\n[b]Wear and mending[/b]: what's built wears out over the years, timber faster than stone, storms most of all. Tap a building for how it stands: sound, weathered, in need of repair, or failing. " +
					"[b]Mend[/b] it from its sheet (or Do, beside it): a tenth of what built it, worked like any plan, with help; each mend puts back half of what it can wear. Below half it keeps out less of the cold and the wet, and food in its store goes off sooner; failing, the roof leaks. " +
					"A household mends its own, so a lived-in village keeps standing. You can mend anyone's, and another household thinks the better of you for it.")
			lines.append("\n[b]Ruins[/b]: a building nobody mends falls to ruin where it stands (a pen or a rack rots away to nothing). Whoever slept there loses the bed, its fire goes out, and what it kept that spoils is lost; some of the rest may lie under the rubble, found by searching it (Do, beside it). " +
					"A village whose people are all gone mends nothing, and its buildings wear faster the longer it stands empty, so it soon becomes a dead village of ruins: nobody can settle it until someone builds a house there, and traders pass it by. " +
					"A ruin can't be mended or built back. It can be [b]cleared[/b] (tap it): a long job, as long as building it, shared like any plan, that gives back the ground, what was still under the rubble, and a share of its stone. You can pick that stone out sooner: Do → [b]Pick stone from the rubble[/b], beside the ruin. Of the old ruins in the wilds, a plain one can be cleared once it's searched out; the named sites can't.")
			# 0.46: raising a building to its better kind where it stands
			var raises := PackedStringArray()
			for id in Upgrades.raisable(defs):
				var to := Upgrades.target(defs, id)
				raises.append("a %s to a %s" % [String(defs.get_def("structures", id).label).to_lower(), String(defs.get_def("structures", to).label).to_lower()])
			if not raises.is_empty():
				lines.append("\n[b]Raising what stands[/b]: a building can be raised to its better kind where it stands: %s. Tap the building (or the Build tab's \"Raise what stands\"): you need the better kind's plan, as you would to build it fresh, and its materials less what the old one gives back (about half of them), and fewer hours. The old building stands and is used all the while: beds, store, hearth. When it's done it is the better kind, with its store, its hearth's fuel, who sleeps there, and its settings kept. At your home that's yours to start, and your household helps." % Words.and_list(Array(raises)))
			if defs.has("structures", "timber_bridge"):   # 0.44
				var tb: Dictionary = defs.get_def("structures", "timber_bridge").bridge
				var sb: Dictionary = defs.get_def("structures", "stone_bridge").get("bridge", tb)
				lines.append(("\n[b]Bridges[/b]: a bridge crosses a stream, bank to bank: choose it on the Build tab, then tap the water (or the bank you'd cross from) and the whole span shows; tap it again to plan it. It runs on over the reeds and lily pads at the water's edge too, while the span allows, so it meets the dry bank; and a timber bridge can be [b]raised to stone[/b] where it stands (tap it, with the stone bridge's plan): the whole span at once, each section's stone brought and worked, walked on all the while. A timber bridge spans up to %d tiles of water, a stone bridge up to %d and is as quick underfoot as a path. Each tile of water is a section of its own, with its own materials and hours: build the one by the bank first, then stand on it to build the next, out across the water (a section touching the far bank can be built from there). A section is walked on as soon as it stands; a plan isn't, so nobody crosses until the planks are down, and then everyone does: you, your household, travellers, and raiders alike. The old mill keeps how a timber bridge was raised and the mason's ruin a stone one; once you know, you can teach it. Your household helps build a bridge you plan for home. "
						+ "[b]A ford[/b] can't be bridged while its stones are down: stand beside it (or on it) and Do → [b]Break up the ford[/b], a tile a round of heavy work (quicker with a pickaxe), and that tile is open water for good. The crossing is gone until your bridge stands, so have its materials ready first.") % [int(tb.max_span), int(sb.max_span)])
			if defs.has("structures", "watchtower"):   # 0.40
				lines.append("\n[b]Stores, workshops, and the like[/b]: a store's room is kinds of thing (a stack holds any number). A storehouse keeps more kinds than a hut and has no beds; a granary takes only barley, turnips, and their seed and keeps them much longer; a root cellar keeps any food three times as long. A smokehouse smokes meat and fish in any season: smoked meat keeps about a year and all its goodness, smoked fish about half a year; dried keeps longer. Crafts made beside a workshop come out better and faster. [b]Everything in its place[/b]: a forge, workshop, loom, infirmary, and granary each keep a few kinds of their own, and an [b]armoury[/b] (stone, a plan to learn) the weapons, armour, and shields; whatever anyone puts away goes to the store that keeps it (food and firewood stay in the huts, by the hearth). Standing at a store at home, Pack → Put away where it belongs does the same with your pack in one tap, into the stores within " + str(Buildings.PUT_AWAY_REACH) + " tiles of you: what belongs in a store further off stays in your pack, and the row and the toast say where it belongs; a store's sheet says what it keeps and where everything else is, and so does the chore board. The sick and hurt lying in an infirmary mend twice as fast, and a healer there can treat a case later. A watchtower lets the household at home see trouble %d tiles off, and a band on the road a day before it camps. A [b]stone watchtower[/b] (its own plan, and a mason's hand) costs more stone and three times the hours, but stands far longer, is harder to break into, sees %d tiles off, sights a band %d hours out, sets the household's mind more at ease and puts more trouble off coming at all; from beside it you see the land about. A timber one can be raised to stone where it stands. Tap one to see how it stands." % [int(Buildings.effect(defs, "watchtower", "sight")), int(Buildings.effect(defs, "stone_watchtower", "sight")), int(Buildings.effect(defs, "stone_watchtower", "warn_hours"))])
			return "\n".join(lines)
		"clothes":
			return ("Clothing you carry is worn: peasant clothes (+%d warmth), a reed cape (+%d, keeps the rain off), a wool cloak (+%d), and a hide cloak (+%d, and it turns a blow). " % [_ins(defs, "peasant_clothes"), _ins(defs, "reed_cape"), _ins(defs, "wool_cloak"), _ins(defs, "hide_cloak")] +
				"The Character sheet shows you large at its top, as the map draws you, in what you have on and in hand.\n\n" +
				"[b]Slots[/b]: clothes go in five slots: [b]body[/b] (peasant clothes, wool tunic, quilted jerkin, leather, or studded jerkin), [b]cloak[/b] (a cape or a cloak, over the body, so a tunic and a cloak both count), [b]feet[/b] (felt, hide, or leather boots), [b]hands[/b] (mittens or gloves), and [b]head[/b] (a fur hood or an iron cap). A [b]fur hood[/b] and a [b]pelt cloak[/b] are sewn from rabbit pelts with no loom: winter warmth for a hunter. One thing is worn in each: the warmest you carry, unless you've chosen one (Pack → Equip; Unequip leaves the place bare). What isn't worn is only carried and adds nothing. The Pack keeps what's worn and what's in hand under Equipped, apart from what is only carried, and so do Give and Trade: giving away the one you wear, with no spare to take its place, is said in red.\n\n" +
				_jerkins_words(defs) +
				_textile_words(defs) +
				_finery_words(defs) + _clothes057_words(defs) +   # 0.57
				"Weapons: a club, a spear, a sling (range 6), and iron ones from a forge. The best you carry is the one you fight with.\n\n" +
				"[b]On the map[/b] everyone is drawn in what they have on and in hand, you and the villagers alike: the weapon their stance takes up (a staff or an idol for Magic, a bow or a sling for Ranged), a shield on the arm when that leaves a hand for it, a cap, a jerkin, a cloak, a pack on the back, boots, mittens, and a purse at the belt. At work it's the tool they work with; asleep, nothing in hand. An enchanted piece glows in its working's colour, and lights up where it is at night.\n\n" +
				"[b]Quality[/b]: gear (weapons, shields, clothes, and tools) comes out plain, good, or fine with the maker's skill: good from level 6, fine from level 21, and more often the more skilled the maker: a master (50) makes good or fine work two times in three. Hungry, cold, worn out, hurt, or sick: good and fine work grow rarer the worse you are, and at the worst (starving, frozen) none comes; a run begun so says what holds you back, as \"Tired: crafted items likely plain\" (or Hungry, Thirsty, Cold, Hurt, or Sick). Each grade is +1 damage, +1 warmth, or for a shield more shots stopped (and a fine one +1 armour), and worth a quarter more in trade and as a gift. Hold an item to read its grade; the Skills card shows your chances. On a picture a good thing glows [color=#2f8a1f]green[/color] round its frame and a fine one [color=#5a3fd0]blue-violet[/color]; shields along its bottom are its armour, a point each, and flames its warmth (Pack has the whole key).\n\n" +
				"[b]Materials saved[/b]: skilled hands now and then save a unit of the materials as they craft (never the food being cooked or dried).\n\n" +
				"[b]More from a round[/b]: what is made by the batch (charcoal, rope, thread, torches, food, and remedies) comes out larger from skilled hands. Clothes, weapons, and tools are made one at a time: skill makes a finer one, never two.\n\n" +
				"[b]Taking apart[/b] (Do → Craft, or a thing's card): gear, clothes, tools, a cart or a lantern you made or found comes apart for some of what made it, more the better your skill in its making and the finer the piece. The rest is lost. It takes a quarter of the making's time and is practice of that skill. Forged things need smithing (taught) and a lit forge; the rest come apart anywhere.")
		"farming":
			var lines := PackedStringArray(["Dig a field (a plan), then sow in season with seed from the store:\n"])
			for id in defs.listed("crops"):
				var d: Dictionary = defs.get_def("crops", id)
				var yields := PackedStringArray()
				for y in d.yields:
					yields.append(defs.count_words(String(y.item), int(y.qty)))
				var sown := PackedStringArray()   # the seasons it is sown in
				for pid in defs.listed("processes"):
					if String(defs.get_def("processes", pid).get("plants", "")) == id:
						for se in defs.get_def("processes", pid).get("requires", {}).get("season", []):
							if not String(se) in sown:
								sown.append(String(se))
				lines.append("[b]%s[/b]%s: sown in %s, %d days to ripen, frost below %d°C kills it; yields %s." % [d.label, " (in a paddy)" if bool(d.get("paddy", false)) else "", Words.or_list(sown), int(d.grow_days), int(d.frost_below_c), Words.and_list(Array(yields))])
			lines.append("\n[b]Seed[/b]: a household keeps seed back for its fields; a grain's seed beyond that goes into the larder as grain (seed corn is grain).")
			if defs.has("crops", "flax"):   # 0.54
				lines.append("\n[b]Flax[/b] is for linen, not food. Pulled, it is spun on a drop spindle (see Clothes and gear).")
			lines.append("\n[b]Clear ground[/b]: a field can't go on woods, stumps, or berry bushes: fell the trees and grub out the stumps (Do → Grub out stumps), or grub out the bush (Do → Grub out the bush), first. Clearing is for the ground: it goes ahead however full your pack is, and the roots' wood that won't fit lies on a pile where you stand. Standing on a field, the work you do goes to that field; only when it can't take it (sown already, say) does it go to one beside you, and Do says which.")
			lines.append("\nTend it every few days or it grows slowly and yields half; harvest when ripe (left standing, it rots). A full pack doesn't stop a harvest: what won't fit goes on a pile at your feet. [b]Tend the field[/b] shows in Do only while a field beside you wants it (from the day before it would start to suffer; a blighted one every day), and tends each one beside you that does, then stops. On the map, a field or young planting that wants a hand now carries a little [b]water drop[/b]; it turns a deeper blue once it is past its time. A blighted crop shows [b]rust spots[/b], more as the blight spreads; a quickened field gives off lime-green motes. A dead crop stays black until it's cleared (Do → Clear the dead crop) or sown over. Your housemates farm home's fields. [b]Rain[/b] (not snow) waters every field: one rained on needs no tending for %d days, so a wet spell spares the round; but rain doesn't weed, so a crop still wants a hand at least every %d days, however wet. A summer drought brings tending round every %d days." % [Farming.RAIN_DAYS, roundi(Farming.RAIN_MOST * 5.0), int(defs.config.climate.weather.drought_tend_days)])
			lines.append(_soil_words(defs))
			lines.append("\n[b]Blight[/b]: a field growing the same crop as the fields about it is open to blight, the more so the more of them there are and the longer this ground has grown that crop; a wet day nearly doubles it. Blight carries field to field of the same crop. A blighted crop loses more of itself each day and fails when it's all gone; a harvest yields what's left. Tending pulls the sick plants, and a blighted field wants it every day. A few fields of this and that hardly ever see it; a village that plants only barley year on year eventually gets bitten. Rotate: sow something else where barley grew. [b]Blight learns a crop[/b]: each field of it that it takes teaches it to jump a tile further and spread a little faster, and it waits in the ground for that crop to be sown there again. On another crop it starts afresh, so gaps between fields help only at first; mixing and rotating always do.")
			lines.append("\n[b]Good seed[/b]: seed is plain, good, or fine, as gear is. The seed a well-tended crop gives back is a little better than what was sown, more so from a skilled farmer, and a neglected crop's is worse. Good seed gives about a tenth more and fine about a fifth, and both sell for more. You always sow the best you're carrying. Fields all sown with one fine line are easier for blight to move through.")
			lines.append(_plantings_words(defs).substr(1))   # 0.54: trees and berry bushes planted
			return "\n".join(lines)
		"livestock":
			# 0.38 playtest: the prices and the young, read from the data. 0.50.3: an animal is
			# bartered for on the trade sheet, at its worth to the seller (Trade.animal_worth).
			var prices := PackedStringArray()
			var cv := float(defs.config.trade.coin_value)
			for kind in ["goat", "hen", "cat", "sheep", "cow", "pig"]:
				if not defs.has("animals", kind):
					continue
				var aw: float = TradeRules.base_worth(defs, TradeRules.ANIMAL + kind)
				prices.append("a %s about %d coin" % [kind, roundi(aw / cv)])
			var hb: Dictionary = defs.get_def("animals", "hen").get("livestock", {}).get("hatches", {}) if defs.has("animals", "hen") else {}
			var young: String = ("\n\n[b]Young[/b]: goats have kids in spring. Hens hatch chicks from eggs: build a [b]nest[/b] beside the pen, stand beside it, and Do → The nest to set up to %d eggs in it, in %s. A fed, grown hen nearby sits on them: while she sits they don't spoil and she lays nothing, and after %s days most of them hatch. Without a hen sitting they keep no better than in the open, and a clutch left for half a day goes cold and starts again. A kid or chick gives nothing until it's grown. Your housemates set eggs in your nest too." % [
					int(hb.get("clutch", 5)), Words.or_list(hb.get("seasons", ["spring"])), str(int(hb.get("days", 6)))]) if not hb.is_empty() else ""
			return ("Villages that keep animals sell them on the trade sheet (Talk → Buy a goat, or Trade: their animals are on their side of the table, yours in sight on yours), for anything they'd take: it is barter, like any trade, at what the animal is worth to them, so a hungry place asks more and one with plenty asks less. Where nothing is short: %s. A village keeps its last breeding pair of a kind (two grown), and sells no kid, chick, or sitting hen. You can sell yours the same way. Dig a pen at home, and keep it in: a loose animal outside walls or a fire is a wolf's dinner. Pens built side by side are one pen: the hurdles between them come down and the animals roam all of it (work them from beside any part).\n\n" % Words.and_list(Array(prices)) +
				"Standing beside a fed animal: milk it, collect eggs, or slaughter it (meat and hide). They graze in the warm months; in winter goats eat hay (cut from meadows in summer and autumn) and hens barley or its seed, and with none for four days, they die, and a starved beast leaves nothing. So as winter comes your housemates slaughter, one a day of a kind, those the stores won't feed through it, down to a pair to breed from, and at any time one that is starving: get enough hay and grain in and none need go. Nobody slaughters a cat or a dog.\n\n" +
				"[b]Feed[/b]: animals feed themselves. One that can't graze eats from the stores at home by itself, leaving the seed for sowing: nobody has to carry it to them, the household only has to have it in. The store sheet and the Food sheet say how many days of feed are put by; the chore board's [b]The animals' feed[/b] and the card at each season's turn say what the winter wants against what is in. A cat finds its own. Barley comes only from the fields.\n\n" +
				_sheep_words(defs) +
				_cattle_words(defs) +   # 0.70
				_pen_words(defs) +   # 0.57
				_sward_words(defs) +   # 0.68
				"[b]Leading[/b]: tap an animal of yours (beside it or its pen) and [b]Lead[/b]: it follows you on a rope, out of its pen too. Walk up to another pen at home and it goes in and stays there; [b]Lead all the hens here[/b] takes every grown one of that kind in the pen at once, so a flock is moved in one go. [b]Let go[/b] leaves it where it stands. It slips the rope if you get more than %d tiles ahead, sleep, or go far off.\n\n" % Livestock.LEAD_MOST +
				"[b]To market on the hoof[/b]: lead one to another village and trade there, and it's on your side of the table. Villages do the same: one with more than a breeding pair of a kind walks one over to a neighbour that has a pen and fewer than two. A drover who comes to your village will sell you what they've brought. A village with a cartload to haul and no cow to pull it gives more for one.\n\n" +
				"[b]Burying[/b]: a dead animal lies a day where it fell. To clear it sooner, tap it (or Do, beside it) and Bury it: a quarter of an hour and it's gone. Its meat and hide went to whoever killed it; one that starved or died of cold had none to give.\n\n" +
				"[b]Taming[/b]: an animal left where nobody lives any more is nobody's, as its store is. Tap it and Tame and lead away (or Do, standing beside it or its pen): a try comes off more often with animal handling, and far more often with its feed in the pack (hay for a goat, barley for a hen), which it eats from your hand. It stays put while you work at it. Tamed, it follows you home like a bought one. It isn't stealing; an animal someone keeps can't be led away.\n\n" + _feral_words(defs) + young)
		"smithing":
			return ("Smithing is taught: ask a smith. Quarry stone and mine ore from rock outcrops (rock is quarried once, its rubble picked over twice, and then it is plain ground; for more stone you dig the land up, which scars it: spells and Oaksinging fail near it), make charcoal at a fire or a smelter, build a forge, smelt iron, and forge an axe (felling timber, faster wood), a handaxe (a weapon for one hand, beside a shield, that fells slowly), a knife, or an iron spear. Anyone taught smithing knows how to smelt iron, and to forge the iron pickaxe, hoe, sickle, and hammer: they are the stone tools' shapes in iron.\n\nThe forge is a plan to learn: a smith shows you (Talk), a written plan teaches it (traders carry them, and ruins turn them up), or you work it out beside one standing (Do, with construction %d)." % int(defs.get_def("structures", "forge").get("build", {}).get("study_level", 0))) + (" A [b]smelter[/b], a stone furnace that smithing villages raise, smelts two blooms of iron a round where a forge smelts one: its plan is learned the same way. Put firewood in a smelter and switch its charring on (Do, beside it), and it slowly turns the wood into charcoal by itself and keeps it. It smelts nothing while it chars, and out of wood it waits for more. Its own fire is only for smelting, and never takes the wood put in for charring. Keep that fire fed and the smelter warms up: hot, it gives up to half as much iron again for the same ore, but it eats more wood, and if it goes out it cools. A housemate can be asked to load it (the chore board). Char everything you fell and the woods about home thin out." if defs.has("structures", "smelter") else "") + ("\n\n[b]Digging the ground out[/b]: with a pickaxe on you, on grass, meadow, or rock, a day's hard digging gives far more stone than quarrying, and now and then ore, or a seam of coal that serves a smelt as charcoal does. It leaves the ground churned and bare: nothing grows there, no building can stand on it, and nothing is gathered from it until it greens over, decades on. A tent, a torch, a campfire, or the like can go there. Ground dug out side by side makes one pit: climbing over its edge is slow going, and crossing its floor a little less so. A [b]quarry works[/b] may stand at a pit, a tile over the dug ground, as it stands over a rock face: a pit head, and digging the ground out within 12 tiles of it goes half as fast again. Wrecked ground strains the land as heavy magic does, so the more you dig for coal and ore, the more the land pays. Villages of miners and masons dig out ground about them when they run short of stone." if defs.has("terrain", "spoil") else "") + ("\n\n[b]New seams[/b]: now and then a new seam of iron ore or silver turns up deep in a rock hill. Word of it starts at the nearest village and travels like any news, and smiths go after it." if defs.has("terrain", "ore_outcrop") else "") + _mint_words(defs)
		"calligraphy":
			return ("[b]A plan[/b] is a sheet with how to make or build one thing written on it. Read it and you know how (a building's plan at Do → Build, anything else at Do → Craft): the plan is used up, for you and for anyone. Plans of different things never stack together; each says what it teaches, and its card says whether you know it and what it's worth.\n\n" +
				"[b]Writing one[/b] (Do → Craft → Write a plan): only of something you know how to make that has to be learned (everyone knows the basic things already), with a sheet of paper and an ink pot carried. It takes %d hours, anywhere. Calligraphy is the skill: a beginner spoils most of what they write, and a spoiled sheet is lost with its ink, but you know at once, never a plan that's wrong. The harder the thing, the harder to write clean. The sheet shows each thing you could write with your chance of it. Every writing, spoiled or not, is practice.\n\n[b]Ink[/b]: berries boiled down at a fire make a pot of it. Anyone can, and it is a scribe's first practice.\n\n" +
				"[b]The trade in plans[/b]: a plan is worth what the thing is hard to make (its skill level, what goes into it, how few know it), more to someone who doesn't know it than to someone who does. A few villages have a scribe, who writes plans to sell in trade (Talk → Trade) and to traders, who carry them on to places where nobody knows the thing. Teaching a friend in person is still free.\n\n" +
				"Ruins turn up plans, for buildings and for things to make, and most often for a craft that nobody alive still knows. Far traders carry them too. A plan burns (Do, beside a lit fire) if nobody else should have it.") % [int(Calligraphy.WRITE_HOURS)] + _apart_plan_words(defs) + _maps_words(defs)
		"hemp":
			var crop: Dictionary = defs.get_def("crops", "hemp")
			var pr: Dictionary = defs.get_def("processes", "form_paper")
			return ("[b]Hemp[/b] is sown in a field in spring only and cut at summer's end (%d days), for its stalks and seed. Not food. A few villages keep hemp seed.\n\n" % int(crop.get("grow_days", 0)) +
				"[b]Retting[/b]: stand beside open water (a stream, a pond, the reeds) and lay the stalks in it (Do → Hemp). They soften in the water: %d days in summer, %d in spring, %d in autumn, %d in winter. Lift them out then (Do, beside them): left %d days more, they rot away. Anyone can lift what's in the water.\n\n" % [int(Hemp.RET_DAYS.summer), int(Hemp.RET_DAYS.spring), int(Hemp.RET_DAYS.autumn), int(Hemp.RET_DAYS.winter), Hemp.ROT_DAYS] +
				"[b]Paper[/b]: retted hemp is beaten to pulp, and the pulp formed on a paper frame (a tool you carry) into sheets, %d a round. [b]Ink[/b]: berries boiled down at a fire, a pot from four. A plan takes a sheet and a pot.\n\n" % int(pr.outputs[0].qty) +
				"[b]Rope[/b]: anyone can twist reed rope; retted hemp broken for its fibre twists into stronger rope, quicker.")
		"talking":
			return ("Walk up to someone and tap them. Chat (opinions warm both ways), ask for help with a plan, to be taught, for work, for treatment, to trade, to be friends, to stay (to live there), to stay the night, to come and live with you, or to buy an animal. " +
				"\n\n[b]From far away[/b]: anyone whose home is elsewhere can be asked to come and live with you, a trader too (\"Ask them to stay\"). The further their home, the more regard it takes and the less likely the yes, though a bed free and a full store here, being your partner, and a hungry home of theirs all make it likelier, and their own home's ties make it less. Someone who comes from far off is homesick a while (belonging and mood suffer, fading over weeks): keep them company and they settle; neglected, they may go home. " +
				"[b]Apart[/b]: a partner who lives elsewhere calls on you oftener than a friend. One who goes home beyond the map stays your partner, and their place sends its traders oftener. When they come round to your home they wait there for you a few days, and stay a day once you're back. Apart %d days it cools between you; apart %d days the partnership fades, nobody to blame. The Character sheet shows a partner who lives apart, how long since you were together, and lets you let them go, no hard feelings.\n\n" +
				"\"Their story\" is their life as the world remembers it.\n\nPeople say yes by how they think of you, and that fades without contact. Friends do favours; strangers want to know you first.\n\n" +
				"[b]Being asked[/b]: people who need what their own household can't give ask someone who could: a healer for a sickness or a hurt nobody at home can treat, food when a household's stores run low. The more you can do and the better you're thought of, the oftener it's you. An ask comes as a petition: it heads Talk, and the Talk button turns ember-orange until it is answered. Say you'll come and it's a promise: see to them within a day (treat them, a dose, a mend) and they think better of you; let it run out and they think a lot less. A no costs a little; no answer costs more, and if someone you let down dies, their household remembers. If the need passes before you answer, the ask lapses and nothing is owed either way. Quarrels are brought to someone both sides respect, and an orphan to the most respected household. At most a few asks a week reach you, one at a time; Talk → Need you shows what you've promised.") % [int(Settling._f(defs, "cool_days")), int(Settling._f(defs, "lapse_days"))] + _services_words(defs)
		"peoples":
			return ("Most folk here are human, but elves, dwarves, and orcs live among them as neighbours. Everyone is one people, shown when you talk to them, hold them on the map, or read their story; yours is on the Character sheet.\n\n" +
				"What each people is like is in the Almanac (Menu → Almanac → Peoples), once you've met one.\n\n" +
				"A gift for a kind of work makes it go faster and makes it quicker to learn by doing. Newcomers, migrants, and travellers may be of any people; far places each have a people of their own; children take a parent's. Two of one people among humans warm to each other a little faster.\n\n" +
				_cultures_words(defs))
		"friends":
			return ("[b]Their sheet[/b]: tap someone and their sheet has who they are and what they think of you at the top, and Chat, the everyday ask, over its tabs. Ask holds everything you can ask of them, Kindness the gifts you could give, About what you can tell of them and what they need of you, and Family their kin.\n\n" +
				"Three ways to be liked. [b]Chat[/b]: a talk warms you both. The day's first counts in full and each more that day half the last (the row says so); after three they've talked enough, and chatting does nothing until tomorrow. [b]A kindness[/b]: when someone is hungry or thirsty, or on their way to eat or drink, or seeing to their fire, their sheet offers to hand them what they're after from your pack for nothing, worth more if they were really going short. " +
				"[b]A gift[/b]: something made (a spear, a cape, torches; never what was only picked or dug, and never food), worth a little, and less each time while the last gifts are remembered. " +
				"You can also hand over what you carry for a building plan at their place, or what someone is short of for the clothes or the axe they're making. Work on another household's field (sowing, tending, bringing in the harvest, which goes to their store) is a hand lent to all of them, and so are their chores, done unasked: water, firewood, or food put in their store, feed for their animals put there (they eat from the stores), and their fire fed. Water, firewood, food, or feed you put in another household's store is theirs; anything else you leave there is [b]kept for you[/b] (yours to take back). The sheet shows their regard for you as a bar, from dislike on the left to warmth on the right, ticked where a friend (30) and the close (60) begin; tap it for the number. At 30, \"Ask to be friends\": the row shows the chance of a yes; turned down, they think a little less of being asked, and won't hear it again for a day or two. It goes both ways: someone carrying food or water will bring it to a neighbour going short, you included, and the worse off first: someone starving comes before any chore, someone merely peckish only when there is nothing else to do. A friend who lives elsewhere will now and then walk over to see you at home, with something from their store. A friend will help with a building plan for a few hours, teach you what they know better, come to your defence when you're attacked (as far as they dare), and treat you. " +
				"Promises are kept by opinion: a friend who likes you less may let you down, and a broken promise is remembered, by anyone who saw it too.\n\n" +
				"[b]Villagers have their own lives[/b]: belonging comes from living and working together, talk, and feasts, and most of all from the people you share a home with: an empty house gives little, though the solitary like it best. Someone who has grown lonely goes looking for company. They call on a friend in the next village, ask them to come and live with them, move to be with people they like, or call a feast. People who think well of each other become friends, friends who think the world of each other become partners, and partners have children. " +
				_children_words(defs) + "A friend who thinks the world of you can be asked to be your partner. Anyone can be asked for something to eat when you're hungry, once a day: they give what they can spare if they think well enough of you.\n\n" +
				"[b]A household looks ahead[/b]: beyond today's needs, the people of a home work toward what the months to come will want, and share the work out between them: food and firewood for the winter, water, a new field when they need one, a house when every bed is taken, the materials for whatever is planned, and arms before the wolves come. With nothing pressing, a villager turns to the craft they live for or do best, and what they make goes into the stores to use or sell. Someone really unhappy sees to their own needs before the chores.")
		"work":
			return ("Anyone settled in a village other than your own household will give you work (Talk → Ask for work): a couple of hours' gathering toward what their household wants most, due in a day, for a wage at the going rate, paid in what you need most of what they can spare. Hand it over and they pay, if they think well enough of you and can afford it; an unpaid wage is a broken promise and sours things. Your own household's work is the chore board, not a wage.")
		"teaching":
			return ("Skills grow by doing. Everyone starts able to forage, hunt, fish, fell trees, and dig stone: nobody teaches those, you get better by doing them. Some others (medicine, magic, smithing) must be taught before doing teaches you anything: ask a friend who knows it (every land has someone who knows each: the hermit, a healer, a smith). Recipes, buildings, and spells are taught too: when you talk to someone, you see which they know and you don't. A lesson counts while you practise the skill with them beside you, or just stand together, with time running. In a Social lesson, a chat with anyone counts as practising it. While you're only standing by at a lesson, Practise plays a short game for that skill that turns a good round into up to two hours of the lesson. Social's is a talk by the fire: let them finish, then answer while they look to you, soon but never over them; the better you get, the more there is to read in them. The game grows more involved as you get better at the skill: longer signs and trails, more to strike or sow, things to leave alone, feints, and faces to read. Its words say what's new. " +
				"The bar under the status shows the lesson. Ask for a different lesson and the teacher switches.\n\n" +
				"[b]Paying for a lesson[/b]: anyone who could teach you a craft and doesn't think ill of you, friend or not, will give you a lesson for pay: Talk → Pay for a lesson. They take coin or food that keeps from your pack, and teach you for about two hours while you stay beside them, as a friend would.\n\n" + _knowing_words(defs) + "\n\nVillagers teach each other too, so what a teacher knows can outlive them. A skill known only by one person dies with them: knowledge is part of a village's legacy.\n\n" +
				"[b]What villagers lean to[/b]: everyone has their own leanings, from their nature (the caring to medicine, animals, and the cooking pot; the bold to the fight and the hunt; the steady to fields and building; the curious to magic, crafts, and foraging; the ambitious to smithing and dealings with people; the timid to foraging and crafts), the attribute a skill leans on, and a little of their own. A skill they lean to sticks faster, and what they learn follows their leanings and what their household lacks: they get good at a few things, not a little at everything. Talk → a friend says what they lean to. Your own character has no leanings: what you learn is up to you.\n\n" +
				"[b]Offering to teach[/b]: Talk → Offer to teach lists what you could teach them: a skill they have none of, magic, a spell, how to build or make something, and the hollow arts. Each skill has its own words, with their name: a skill they have none of reads as teaching it (\"Teach them the craft of magic\", \"Train them with a blade\", \"Show them the fields\"); one learned by hours shows how far along they are (\"10 of 30 hours\") and is taught to the end in one lesson, after which the spells you know can be taught too. A skill they already have reads as bettering it (\"Spar with them\", \"Hone their cooking\"): you can offer to improve while you are better at it than they are: a lesson that raises their level. To teach or improve a skill at all you need level " + str(Tutor.TEACH_LEVEL) + " in it yourself; below that the row stays, greyed, and says so. They take it by how well they think of you, as with anything you ask; a spell's lasting price only from someone they trust. Agreed, it is a lesson like any other with you as the teacher: stay beside them with time running. Turned down, they won't hear the same offer again that day. [b]Asked to teach[/b]: a friend who wants a skill you can teach (level " + str(Tutor.TEACH_LEVEL) + ", and better at it than they are) comes and asks you, with a card: whenever their village needs it, and now and then for one their nature leans to. Yes starts the lesson at once, as if you had offered it; no costs a little of their regard, as any offer turned down. The hollow arts are another matter: a follower of the Quiet or a village set against magic always refuses, and anyone else only takes them from someone they think very well of. A refusal costs you some of their regard, and they remember you asked.")
		"trade":
			return ("Tap someone → Trade. Two lists: what you offer and what you ask, each with what it's worth [i]to them[/i]: an item is worth what it does for their needs now, and more when their stores are short of it. " +
				"Tap + or − on a line for one more or one fewer; hold it for all of that thing or none. The verdict, what's on the table and Offer stay at the top as the lists scroll: the verdict says whether they'd call it fair; Offer sends it. Friends take a little less. Coin is an item everyone values the same, hungry or full, and scarce out here: a day's food is two or three coin, and every coin struck at a mint makes each one worth a little less.\n\n" +
				"[b]What spoils[/b]: food going off is worth less, and nearly rotten food a fraction of fresh, both what you offer and what they sell; the line says so (going off, nearly rotten).\n\n" +
				"[b]Prices follow need[/b]: a deal is priced one thing at a time, against what they'd hold by then. The more their stores already hold, the less each more is worth: a full cellar pays less for each turnip than the one before, food they couldn't eat before it rots is worth next to nothing to them, and they let their own glut go cheap. A second copy of a plan is worth far less than the first, and less again to someone who already knows it. What they're short of comes dear: stone for the stone house they want or the building they've begun, feed when their animals won't have enough to last until the grazing comes back, a food none of them has had lately when they want a change. The sheet says why in a few words (they have plenty, it's on the turn, they need stone, they're short of it). Villagers and traders deal by the same rule.\n\n" +
				"[b]What people keep[/b]: gear, clothes, and tools are worth full price to a household with up to one a head; beyond that each more is worth less, so a village with a rack of spears won't pay much for another.\n\n" +
				"[b]Animals[/b]: a village's goats, hens, and cats are on its side of the table (all but the last of each kind, no young, no sitting hen), and yours in sight are on yours. One is worth what it gives the one who'd keep it, and less where they have more than one a head. Barter for one with anything they'd take (see Livestock).\n\n" +
				"Prices are the storyteller's voice: what things cost where is news like any other (see News and prices). Buy where something is cheap and carry it to where it's dear.\n\n" +
				"[b]Villages trade with each other[/b]: now and then a village with food or goods to spare sends someone down the road to a neighbour that's short, and one that's short goes to buy, to whichever neighbour would give it the most food for what it can spare. [b]Making to sell[/b]: where the land about a village gives little food, a household that can make something worth more than the food it could gather, such as a smith's tools, makes that instead, and its carriers take the goods to whichever neighbour gives the most food for them. A smith's household short of food puts its own forging by until it is fed again. A village that needs a tool nobody there can make sends to a smiths' village for one, and goes further for it than for food. Sometimes one comes to your home instead, to trade or to buy what you have spare, and waits by the store most of a day: talk to them and trade from their pack. They never take from your stores themselves.\n\n" +
				"[b]Market day[/b]: a village with a market stall, yours too, holds a market every fifth day. Its neighbours' carriers and traders from afar aim to be there for it, and on the day anyone there trades with anyone, even someone who'd rather not deal with you on another day, and asks a little less. Carriers who come stay by the stall a while, so you can trade from their packs. Word of what things cost passes at a market. News and the Realm say when the next one is, and you're told in time to go: on the morning of your own village's, and the day before one you've heard of within a day's walk.\n\n" +
				"[b]The carrying trade[/b]: a village with a trading bent watches what things cost where its people have been, and when something is cheap in one village and dear in another it sends someone to buy it at the one and sell it at the other, bringing food home with the difference. Food goes the same way: where a village has more than it can eat and a neighbour is going short, a trader buys from the one and sells to the other, taking goods when the hungry have no coin. A traders' village lives by it. News → Prices shows where you've heard a thing is cheapest and where dearest, so you can do the same.\n\n" +
				"[b]Trading partners[/b]: two villages that deal often become trading partners. Partners deal on better terms, go to each other first, and tell each other everything when their people meet. Left alone the tie fades, and a raid or a theft between them ends it at once. The Realm shows who trades with whom.\n\n" +
				"[b]Leaving goods to sell[/b]: beside any market stall, even your own village's, you can leave things that keep with whoever keeps it. Plans, maps, and scrolls count, and go to whoever hasn't read them. They sell them to the carriers and traders who come while you're away and keep a share, a smaller one the better they think of you. Come back to the stall to collect the coin, or to take back what hasn't sold. Villagers' carriers do the same with what they couldn't sell, and villagers who long to be rich with what they make.\n\n" +
				"[b]A warehouse[/b] is a stone storehouse built up: it holds the most of any store and food keeps longest there. A traders' village with one buys food in at harvest, while it is cheap, and sells it on late in winter, when it is dear. The plan is the traders' own: learn it from one of them.\n\n" +
				"[b]Your own village[/b] never sends anyone by itself. When it lacks something a neighbour has, one of your villagers asks its head first, saying what they'd take: you, if you head it. Say yes and they pack just that from the stores and go; whatever they get comes home to the stores. Say no, or leave it, and nothing moves: they may ask again in a few days. A head who isn't you says yes as they think of the one asking. Traders from beyond the map come from the villages of the next lands and carry what those villages have to spare; their coin is their village's own.\n\n" +
				"[b]A handcart[/b] lets you carry four times as much: traders come with one, a market town's trader sells one, and you can make one (Craft, at crafting 8) and go trading yourself. [b]A sumpter pack[/b] is the traveller's load: worn on the back, it carries twice as much and a full one slows you only a little. You can make one too (Craft, at crafting 4). [b]A pikau pack[/b] is smaller, sewn from rabbit pelts alone, and anyone can make one: it carries half as much again, and even a full one hardly slows you. Carrying more than one of these, only the best counts. " +
				"A loaded cart is slow going: each step takes longer by how full it is, so an empty cart keeps your pace and a full one halves it (traders' too). Pack & Storage and the status line say how fast you're walking. " +
				"[b]In a fight[/b] nobody pushes a cart: as a fight starts, anyone with one lets it go (a sumpter pack or a pikau pack too), and it and whatever they couldn't carry without it are piled where they stood, for anyone to take up again.")
		"news":
			return ("[b]News is something people carry.[/b] Whoever sees something happen knows it: a death, sickness, a raid, a hungry band's camp, wolves, frost on a field, a birth, a newcomer. A village knows its own store and its own prices. Traders bring word of the places they come from and pass through; a migrant brings their home's troubles.\n\n" +
				"[b]It travels by talk.[/b] A chat passes the freshest news each way. A household shares what it heard of an evening, so your housemates tell you what they picked up in the village. Someone standing by you may mention something. [b]Talk → Ask what's new[/b]: a stranger tells you a thing or two, someone who thinks well of you all of it, and anyone tells you what things cost where they live. Your Social makes all of it work better: a stranger tells you more, people open up to you sooner, a chat brings more, and those about you mention things more often; with a poor Social a stranger tells you only one thing.\n\n" +
				"[b]Menu → News[/b] shows what you've been told since you last looked, with who told you; [b]Everything you've heard[/b] at its foot keeps all of it, newest first. Over the news, [b]Healers[/b], [b]Smiths[/b], and [b]Teachers[/b] each list who you have word of for that need, nearest first, then the news that goes with it. [b]Teachers[/b] lists who could teach you a skill you lack, a recipe or a building you don't know, or better a skill you have. Tap the lit one again for the news. [b]Trading[/b] (a tab of News) lists the traders you have word of, and finds goods: type what you're after (linen, say) and it shows which villages you have word of hold some, and which traders about carry it, with what one costs there, cheapest first. What matters to you (trouble near home, hard times, a friend, a trader on the road near home) is also said aloud, a few times a day at most. [b]Prices[/b] (a tab of News): what your own village and then each place you've heard of pays for staples, in coin, each staple its picture and price: green when cheap, red when dear, an arrow when it has risen or fallen since you last heard. Under each village is how long it is from yours, on foot and by oxcart, or what stops a cart. Buy where it's cheap, sell where it's dear. Nothing heard yet? Anyone can tell you what things cost where they live (Ask what's new), and traders know their home's. A trade shows you the prices where your trading partner lives.\n\n" +
				"[b]What it does[/b]: word of a band, wolves, or a raid near home unsettles people (safety) and has a household make spears. Word of hard times (a far place's bad season, a neighbour's empty store, dear food) makes food worth more to whoever heard it and has a household put more by: prices rise before the trouble arrives. News goes stale: wolves in a few days, a death in a couple of weeks.")
		"reputation":   # 0.59 (sim/systems/repute.gd; numbers from data/config/repute.json)
			var rc: Dictionary = defs.config.get("repute", {})
			var good := PackedStringArray()
			var bad := PackedStringArray()
			for d in rc.get("deeds", []):
				(good if bool(d.good) else bad).append(String(d.as))
			return ("[b]What you do gets about.[/b] There is no score: a reputation is word of what you've done, carried as news. Heal someone, build a well for another village, give a fine gift, and the one you did it for, their household and whoever saw it know it first; then it travels as all news does, in chats, of an evening at home, with traders to the places they call at and home to far places, with a friend who calls. Do it again and the word grows stronger; let it be and it fades over a year or two.\n\n" +
				"[b]Known for[/b]: being %s; and, ill, being %s. Several at once: a healer who steals is known for both.\n\n" % [Words.or_list(Array(good)), Words.or_list(Array(bad))] +
				"[b]Hearsay sets first regard.[/b] Someone who has never met you starts from what they've heard, and each village weighs it its own way: casters are welcome where they cast and not where magic is hated; a hunting village prizes a hunter, a hungry one a provider, miners, and smiths fine gear. Someone who knows you already thinks only a point or two more or less of you for each thing they hear. Everything else follows from regard: doors, prices, a yes, friends, who is asked for help, and how far places think of you.\n\n" +
				"[b]A bad name[/b]: strangers who have heard ill of you shun you. They won't talk or trade (\"We've heard about you. Go on, get out of here.\"), keep their doors shut, and watch their stores. Nobody attacks you on hearsay: only those you actually wronged, and their kin, hold it against you (see Trouble and fortune: grudges). Casting is seen and told too: where they hate magic they'll want you gone sooner, but only the village that saw you cast tells you to leave.\n\n" +
				"[b]People seek you out[/b]: someone sick whose household can't treat them asks a healer they've heard of, from anywhere, and if that's you and they live beyond sight, they walk to your home to ask in person (while you're home). A village with a building wanting hands may send someone to ask a helper it has heard of. Villagers get names the same way: a good healer is asked more, a thief is shunned and finds no village to move to.\n\n" +
				"[b]Seeing it[/b]: the Character sheet's [b]What people say of you[/b] says what you're known for and where. A village's board (tap one of its huts) says what they've heard of you there. A stranger who has heard of you says so on their Talk sheet.")
		"raids":
			return ("When a village's store runs dry its people know it, and word gets round (see News and prices). Then the hungry come at night for a store that has food: yours. " +
				"A raider is a thief, not a fighter: engaged, they run; and if anyone of the household is [i]awake[/i] within a few tiles of the store, they turn back empty-handed. Asleep or away, you're robbed, and you hear of it when you're back. A band is bolder: its raiders press on and fight. A raider making off with your goods is still a foe until clear of the place: the household goes for them, and one who falls drops what they took. Empty-handed, they are only chased off.\n\n" +
				"[b]Waking the house[/b]: raiders come while households sleep, and a sleeper sees nothing. Tap a sleeper and [b]Wake[/b] them, or, with raiders about, [b]Rouse the house[/b] (a row on the Stance sheet while sleepers are about, and on a sleeping housemate's Talk sheet): every sleeper of the household within earshot wakes. Woken, they face what's there by their stance (the Aggressive and Protect go in, the Defensive stand to, the unarmed and the timid run) and don't go straight back to bed. They wake as tired as they were, a little groggy and put out; woken for nothing, they think a little less of you. Someone who has collapsed can't be woken until they've slept off the worst. Anyone awake who sees raiders near home, or fights them there, shouts the house awake, you as much as anyone: shoot a raider at the gate and the household within earshot wakes, and so does whoever comes to your side.\n\n" +
				"Anyone going for one of yours (a housemate, a friend) is your household's foe too: they come when called and stay in it until that one is safe, raider or not. That goes for you as well: with the household fighting raiders within sight, you're in it by your stance (see Fighting: your side's fight), and the Fight button joins it at once.\n\n" +
				"[b]By water[/b]: a band camped near a river may build itself a longship, and some nights it comes by water instead of the road: a few of them sail it to the bank nearest your stores, run it up the bank and come on foot from there. The longship stays where they landed it: drive them off and it's anyone's to take.\n\n" +
				"[b]Seeing raiders off[/b]: whoever kills, knocks down or puts to flight a raider near the village they came for is thanked: everyone there thinks better of them, you or anyone else.\n\n" +
				"[b]Away from your eyes[/b]: a raid on a village you can't see is settled by the numbers, not left to the thieves: a thief is turned back if the place keeps a watch, and a band meets the household awake, roused, or ready, behind its palisade, with its wards and its neighbours. Either side can lose people. A caught thief holds it against whoever caught them; a robbed household's head holds it against the thief (see Trouble and fortune).")
		"bands":   # 0.67 (sim/systems/trip.gd)
			return ("[b]Set out with a band[/b]: Talk → Band. Pick what you'll do and where: a [b]Raid[/b] on a village's stores, a [b]Caravan[/b] (goods to a village, or out a gate to a far place), a [b]Hunt[/b] (deer, rabbits, and snares), [b]Foraging[/b] (berries, mushrooms, and roots), [b]Fishing[/b], a [b]Patrol[/b] (a band's camp, a place you've heard of, or round home), [b]Tend[/b] (a healer's round to a village with sick), [b]Seek a teacher[/b] (a skill nobody at home knows, learned elsewhere), or [b]Strike out[/b] (leave for good, to found a village on new land: see Founding a village).\n\n" +
				"[b]Who comes[/b]: ask anyone, of any village, on their Talk sheet: Join my band? They weigh what they think of you, their nature and the trip: the timid won't raid, the bold will; a hunter comes to a hunt, a fighter to a raid. Their answer comes with a reason. Someone keen may come and offer of their own accord before you leave. Those who join come to you; when you Set out, whoever is near and able comes along. Out with the band (or leading your household out against a band), [b]Help me: join my band[/b] on someone's Talk sheet takes them on there and then, by the same answer, and they take their place in the formation. One of your household asleep while there's a fight on is woken by the asking and comes ([b]Help me: wake and join my band[/b]); Rouse the house does the same for every sleeper within earshot who'd come.\n\n" +
				"[b]Out[/b]: they keep with you, fight when you do, sleep when you sleep and eat from their packs (anyone going hungry with nothing left goes home). At a village a raiding band goes for the stores; the robbed hold it against you and word of it gets round. A caravan's carriers pack what home can spare (a handcart if there is one: it carries more) and deal at the stores there; a caravan to a far place goes on through the gate without you and is back in days (alone, you take it as far as the gate, and the land beyond is yours to walk on into). Hunters go after the deer and rabbits they see, and set snares (each needs a snare of their own); foragers forage and fishers fish, for most of a day. They work within about 10 tiles of you, and come back to you if they stray further: walk on and they follow. Until you set out, tap the band's row to send it somewhere else. Out, the [b]Band status[/b] button under the menu shows each of them, what they need and what they're doing, and the orders you gave. A patrol fights the band, sees the place, or walks round home. [b]Setting out[/b], everyone in the band takes a day's food and water from home, and a sumpter pack or a pikau pack each if home has them. [b]When it's done[/b], one of them asks you what now: home together, stay on another stretch, or go on to the next ground. Leave it unanswered and they head home. Go home calls it off at any time.\n\n" +
				"[b]Who minds home[/b]: if you head your village and take a band, you leave someone of your household in charge (the steadiest is suggested; you can pick another). They answer any demand while you're away by their own nature: the timid pay a band off, the bold refuse it. They make decisions but change no settings and send no war parties: the covenant, who may stay, and what the village is about wait for you to come back, and the same holds when you stand in for someone. You hear what they decided when word reaches you: from them when you're back, or from anyone who knows. Going alone, the asking still reaches you as ever.\n\n" +
				_explore_words(defs) + _tend_trip_words() + _seek_trip_words(defs) + _permanent_words() + _orders_words())
		"pacts":   # 0.69 (sim/systems/pacts.gd)
			var P = load("res://sim/systems/pacts.gd")
			return ("[b]Two kinds[/b], between any two villages. [b]Protection[/b]: one defends the other, which pays it a [b]tithe[/b] of %d%% to %d%% of its stores each week, set when it's made. [b]Alliance[/b]: each stands by the other, no tithe. Only a village's head makes and answers them: you, while you head yours.\n\n" +
				"[b]Making one[/b]: Talk to another village's head → Pacts: offer your protection, ask for theirs, offer an alliance, or demand a tithe. They weigh it: your strength against theirs, any danger at their door, the tithe, what they think of you and have heard of you, their nature, and how far off you are. A head in danger may ask you; so may one who has heard you stand by people; a village you saved may offer itself in thanks. Their asking comes as a petition. Heads make pacts among themselves the same way.\n\n" +
				"[b]The tithe[/b]: each week one of theirs carries a share of their stores to the protector's. Up to %d%% it builds goodwill; above it, resentment.\n\n" +
				"[b]Demanding[/b]: by threat, and not in a new world's first week. Their head yields only to far greater strength. Either way they hold it against you and word of it goes round: a tyrant's name. A refused demander with the nerve may come for it.\n\n" +
				"[b]A reeve[/b]: heading your village, send a reeve to another village's head for its dues, once (Realm → the village, or Pacts in their head's Talk): goods worth a share of their stores, coin first, into yours. They pay if they fear you, and think a little less of you; or refuse and hold it against you. One reeve to a village a month.\n\n" +
				"[b]Endings[/b]: either side can end it: honestly, a little regard; while the other is in danger, a lot, and a grudge. A broken word (no help when called, twice, or a tithe withheld) ends it with a grudge, and word of it goes round. A cowed, over-taxed, or resentful village, a new head, or one that sees its protector grown weak throws it off, and a bold one may raid. A stronger village can take another's protected village with better terms.\n\n" +
				"[b]Realm[/b] (the button over Pack & Storage) has two tabs: [b]Your village[/b] (its standing, its trade, its pacts, and its border) and [b]Elsewhere[/b] (every other village, the bands, and their pacts and borders). It lists every pact, and who makes your village's. The map draws them too: lines between, protected villages tinted.\n\n" +
				"[b]What you've heard[/b]: under the pacts, every other village you've heard of or seen, with what you know of it: its ways (against magic, say), how many live there, how well off they are, the price of food, and trouble lately (raids, sickness, a band near, the dead walking), each with how long ago. Only what has reached you: news you're told or overhear, prices from trading, and what you see standing in a village yourself. A village you know nothing of says so. Tap one for the rest.") % [
				int(P.TITHE_LEAST), int(P.TITHE_MOST), int(P.TITHE_FAIR)] + "\n\n" + text("pacts_defend", defs)
		"borders":   # 0.78 (sim/systems/culture.gd)
			return ("[b]Draw[/b]: every village has a pull on the land about it, from five things: its people, the kinds of building it has, its wealth, the food it has laid by, and its fields and plantings.\n\n" +
				"[b]The border[/b] reaches past a village's own ground by about a third of its draw in tiles: it creeps out as the draw rises and falls back as it drops. Burned buildings, fewer people, empty stores: the border shrinks with them.\n\n" +
				"[b]Inside a border[/b]: wolves and other hunters don't come up in its inner half (they still prowl its outer edge), and bands won't camp in it. Worked-out ground and land worn by magic heal faster. Settlers from beyond the map go first to the village with the most draw; traders call oftener at a home with draw; people weighing a move are pulled toward it. Neighbours within one another's border lean toward pacts and answer a call to arms more readily. Its head's name grows with it.\n\n" +
				"[b]Taking a village in[/b]: when one village's border covers most of another's ground and it draws far more, its head chooses: take them in, or let them be. Let be, the smaller keeps its own buildings and a tight border, inside the bigger one's. Taken in, the smaller one's head yields (it becomes a quarter of the bigger village, which leads it; its houses and stores stay) or rebels (a feud, raids both ways with no regard lost over them, until a pact is made, a lost fight brings its head to yield, or the draw shifts). A head weighs it by how well the other's ways suit them, the fighters on each side and their nature: the bold rebel, the timid yield. In a quarter each person stays or leaves; those at odds with the bigger village's ways leave. No pact between them: a pact keeps the smaller one safe.\n\n" +
				"[b]Your part[/b]: heading your village, the choice comes to you as a petition, either way round; and if your village is taken in, you choose whether to stay. Word comes days before a bigger border closes round home. A village bigger than yours can take yours in.\n\n" +
				"[b]Breaking away[/b]: a quarter breaks away when its people turn against the head who leads them, or when the bigger village's draw falls below the quarter's own. Its most respected person leads it out.\n\n" +
				"[b]Realm[/b] lists every village's draw (a bar and its three biggest reasons, rising, or falling), its border in tiles and how it stands; your home's row says what would raise it. The map draws each border as a dotted line in the village's colours; where two villages' borders would overlap, the lines push on each other and meet halfway between their grounds. A wildling band's ground has the same dotted line, in its own colour, once you've seen its camp; it never grows.")
		"groups":
			return ("Hungry people who leave a village don't vanish: two or more form a band in the wild under the strongest, and a hungry band raids in numbers. " +
				"A band camps well clear of every village and never inside a village's border; a camp a border grows around moves off. " +
				_roving_words(defs) +
				("A band's leader can be asked to bring the whole band in to settle at your home, on their Talk sheet: they come if the leader thinks well enough of you and there is a bed free. A band follows its leader by opinion; a despised leader is replaced."))
		"fighting":
			return ("[b]A fight's screen[/b]: while you fight, the screen is the fight. Along the top, one row of icons: Menu, Zoom, Formation (the six pictures, when you lead; greyed when you don't) and Stance. Stance opens the Stance sheet: Flee first, then your own stance cards, then the ready-made ones; the fight waits while it is open. At the bottom, from the top down: the fight log, a line or two of what you do, what is done to you, and who on either side is slain and by whom (the bell beside it opens the whole log of this fight); your needs, every one with its bar, the last showing your HP (a bar and the number) with your Strength beside it; and Fight / Tap to pause across the bottom, which runs the fight's time and pauses it. Over the map only the big moments float: a kill, a critical blow, someone running, a charge, a line holding. [b]At HP 0[/b] that last chip turns to your Strength, in red: the blows take Strength now, and at Strength 0 you die. The rest (the d-pad, Do and the others) comes back when it's over, and the fight's log stays under Notifications as The last fight. [b]In a fight you don't walk[/b]: your stance and your side's formation move you (see Formations), and Fight pauses and goes on. With something hostile only near, the pad stays, so you can walk away, and the last need chip shows your HP.\n\n" +
				"[b]Your side's fight[/b]: when raiders, or anyone else, fight someone of your household within sight (or a wolf goes for one of them), it is your fight too. The fight's screen shows, a word says who is fighting whom, and the fight runs itself: the clock goes on and you join it by your stance, until it's over. Tap Fight to pause it (the fight waits), and again to go on. Left to yourself you take part by your stance, as anyone would: Aggressive and Protect go in; Defensive stands its ground and strikes any foe within its weapon's reach where it stands (a bow and a bolt reach far), never stepping toward one, and goes to the help of one of yours or of your band set upon within 6 tiles; on Flee you run from it, and until you are in it the pad stays, to get away. In your side's formation you take your place in it (see Formations). When nobody of your side has been fighting within sight for a couple of minutes, your part is over and the button turns off. A beast minding its own business is left alone unless you tap it, or it goes for you or one of yours. Only what is hostile to you counts as a foe (its name is red): one of your own village out raiding somewhere else is not, and its name stays your village's sky blue. At or near home a beast is the household's fight once any of you is in one with it: one of you goes for a boar or a wolf (anything that fights back; a rabbit or a deer is the hunter's own), or it goes for one of you or your animals. Every grown fighter of the household within sight comes to it by their stance, as to a raider, and so do you; children, the badly hurt, the laid up, and anyone on Flee stay out of it. Away from home a hunt is the hunter's.\n\n" +
				"Every blow in hand lands; a shot can miss (below). Damage (the weapon's die, less the target's armour; a spell goes straight through armour, and only a ward turns any of it) comes off [b]HP[/b] first (your guard, back quickly with rest) and then [b]Strength[/b]; at Strength 0 you die of wounds. " +
				"A blow into Strength is a critical and may leave an injury.\n\nEach round everyone decides, closes, steps back, or runs, but a blow in hand falls only every few rounds and a shot or a bolt more slowly still (the draw, the reload), so there are rounds between blows for closing, taking a place and keeping your nerve; one method at a time (a bolt or an arrow, never both), and a fight that ends doesn't rest the arm for the next. The clock slows while you fight, so you have time to choose. " +
				"Tap a wolf to attack it (or hunt a deer); when something hostile is close the line at the bottom says so, and Stance is there to choose how to meet it. Allies: your housemates come to your defence (unless they are unfit to fight, breaking or set to Flee), friends from elsewhere may, and they fight beside you as one side (see Stances: fighting together): whoever comes to your side takes up your fight, coming over to strike whoever you're fighting, not just standing by you. " +
				"Hunting skill helps a shot at an animal: a hunter knows where it will be.\n\n" +
				"[b]Shots can miss[/b]: an arrow, a sling-stone or a bolt (firebolt, frost shard, any spell thrown in a fight) lands by a chance, and a miss spends the shot (a bolt is still paid for) and floats \"Missed\". The chance rises with your skill (ranged, or magic for a bolt; half your hunting counts too at an animal), a little with Dexterity (Willpower for a bolt), and falls with distance: far off it is much harder. The target counts: a rabbit is small and quick, a deer easier, a boar a little easier, but anything coming straight at you is hard to stop (a charge, a wolf closing); someone in a fight dodges a little, and one running away more. A beginner misses often; the practised hit most of the time. The weapon sets how hard it hits, not how often: a longbow hits harder than a bow, no more surely. A missed shot still teaches. Blows in hand (a stone fist too: it is struck from beside the foe), and spells that aren't thrown (mend, ward, calm...), never miss.\n\n" +
				"[b]Starting a fight with someone[/b]: Talk → Attack (last on the sheet), then a second tap that says who would see it. Set on someone who hasn't raised a hand to you or yours and they think far less of you, and so do their household and anyone close enough to see it; a friendship with any of them may end on the spot, and word of it goes round. Their friends and housemates near by may come to their side, and if they die of it their kin hold it against you. It's the same for anyone who does it.") + _elder_words(defs) + _training_words(defs) + _arms_words(defs) + _fight_magic_words(defs)
		"arena":   # 0.66 (view/arena_view.gd, sim/systems/arena.gd)
			return ("[b]The Arena[/b] (Menu → Arena, in the You card) is for practice: pretend matches, as many as you like. Nothing in it is real. Each match is fought in a world of its own, made fresh: copies of you and your people, with what you carry, know and wear, and your stances. Nobody is hurt, nothing is used up or learned, no one thinks any differently of anyone, and no time passes at home: leave, and everything is exactly as you left it.\n\n" +
				"[b]Setting up[/b]: who fights on your side (you, and your household's fighters: each has a switch, in or out); how each of them fights (tap a name: an intent and a way they can fight, shown as two pictures on their row, or for you one of your stance cards; for these matches only, and kept for the next); the opponent; and the ground (an open field, behind a palisade, woods, the land round your home with its buildings as they stand, or a bridge over a river). " +
				"[b]The opponents are matched to your side[/b], to make an even fight of it whoever you bring: a bandit band (more of them, then better armed and armoured, then more skilled; never all alike, and against a side of archers some bring bows and some shields), a band with a hedge mage, a wolf pack or a sounder of boars (more of them, then fiercer and bigger: bring the whole village and a pack comes), the restless dead (more of them, then armed); or a [i]mirror match[/i]: your own side's doubles, the same people with the same gear, skills, and stances. " +
				"Two sliders change how a fight runs, for the Arena alone: [b]attack speed[/b] (higher: blows and shots come sooner) and [b]charge speed[/b] (higher: a charge covers more ground a round), each from 0.25 to 3, with 1.00 the game as it is.\n\n" +
				"[b]A match[/b] starts at once: both sides go for each other, and you fight as in any fight, by your stance (you lead your side, in the formation chosen in the setup; the opponents choose theirs as any leader would). The view opens wide enough to see both sides and keeps the fight in the middle; it never zooms by itself: Zoom is yours (closer, normal, and the opening view again), a drag moves the map about, and Centre (or a tap on yourself) brings it back. Fight / Tap to pause runs it and pauses it; Menu pauses it too; Flee (on the Stance sheet) ends it. A side down to a third of itself against three times as many gives up, so a match is over before the last of them is cut down.\n\n" +
				"[b]After a match[/b]: who won, how many rounds it lasted, and a row each: damage dealt, damage taken, healing, and warding given. Tap a row for what that person did: blows struck and landed, who they fought, what they brought down, spells cast, the healing, and warding they gave and got (HP mended, and the damage a ward really stopped), and how it ended for them. Again is the same setup, a fresh match.\n\n[b]Getting about[/b]: every page of the Arena has Back under it, to the page it came from (a person's stance to the setup, a person's match to the result, the result to the setup); only the setup's Leave arena takes you out, back home as you left it. Every match is kept in a log on the phone, for looking over later.")
		"formations":   # 0.67 (sim/systems/formations.gd, view/formation_pic.gd)
			var fl := PackedStringArray(["[b]A formation[/b] is how a side stands about its leader in a fight, built on everyone's stance: those who hold their ground (Defensive, Protect, hand to hand), those who go in hard (Aggressive, Subdue), casters, archers, and the weak (children, the old, the frail, and unarmed) each have their place. Every band and every village has a leader who sets it: a band's leader, whoever leads people out, a village's head.\n"])
			for id in defs.listed("formations"):
				var fd: Dictionary = defs.get_def("formations", id)
				fl.append("[b]%s[/b]: %s" % [fd.label, PlainNotes.of(String(fd.get("notes", "")))])
			fl.append("\n[b]In a fight[/b] each takes their place and keeps it, striking what comes within reach, and goes back to it when drawn off. A foe at arm's length is fought as their stance has it. A leader who holds their ground holds the formation where it stands; one who goes in takes the whole formation to the foe, a step at a time, until the front meets them. [b]Those who go in hard[/b] hold their places only until a foe is near the side, or until nobody has come any closer for a little while; then they charge, and fight as their stance has it, while those who hold their ground keep the middle and the casters and archers keep their rows. Behind a palisade they hold. A wedge goes in as one, as fast as its slowest, and sets on the foe all together.")
			fl.append("\n[b]Choosing[/b]: when you lead a band or your village, the Stance sheet's Formations tab has six pictures of who goes where (squares hold, points go in, a diamond is a caster, rounds are archers, small rounds are kept safe). In a fight it is the Formation icon on the top row. Until you choose, your side fights Loose. Other leaders choose by the ground and their nature: behind a palisade, a shield wall at it; with many archers, a skirmish; with children or casters to keep, a ring when timid or caring or outnumbered; the bold drive a wedge; a mix of holders and hard hitters, a flank attack. Their Talk sheet shows the formation their people follow.")
			fl.append("\n[b]Your part[/b]: a fight is fought for you. Choose a stance (and a formation, if you lead), tap Fight, and it goes by itself: you take your place, close, or hold as your stance has it, and strike. You don't walk in a fight; tap Fight to pause it, and change your stance (or the formation) while it waits. Flee runs from it. Fighting by a stance card, you go by the card, not by your place in the formation.")
			return "\n".join(fl)
		"stances":
			var lines := PackedStringArray(["[b]Stance[/b] (the button by the pad, or the Stance icon on the top row in a fight) is how you fight: an intent and a method.\n"])
			for id in defs.listed("intents"):
				var d: Dictionary = defs.get_def("intents", id)
				lines.append("[b]%s[/b]: %s" % [d.label, PlainNotes.of(String(d.get("notes", "")))])
			for id in defs.listed("methods"):
				var d: Dictionary = defs.get_def("methods", id)
				lines.append("[b]%s[/b]: %s" % [d.label, PlainNotes.of(String(d.get("notes", "")))])
			lines.append(_card_words())
			lines.append("\nMorale: a side checks its nerve (a Willpower roll) at its first loss and again when it is down to half, and anyone whose guard is gone (HP 0) checks theirs; a broken nerve panics and runs, at a run. With friends about, nobody chases a foe who has broken and got clear: a fight can end with both sides standing. Fleeing on foot rarely outruns a wolf; run [i]toward[/i] safety. A panic isn't for good: the panicked try again to steady every minute, and steadied, they fight by their intent once more, with whatever suits the reach (the spear when the foe is at arm's length). Choosing a stance while panicking is a try at steadying, once that minute has come.")
			lines.append("\n[b]Giving ground[/b]: badly hurt, Defensive, Protect, and Subdue don't turn their backs. It steps back as its pace allows, striking every round, toward walls, a fire or a settlement where a wolf gives up; whoever is on it follows, so the step gains no time for either side. Only Flee runs, from the start, and anyone whose nerve breaks.")
			lines.append("\n[b]When the method can't be used[/b], the blow falls back for that round, the intent unchanged: Magic to Ranged when no bolt can be paid for (or none is known), Ranged to Melee when there's nothing to shoot or a foe is at arm's length. A sling or a bow is useless hand to hand: with a foe beside them anyone fights with what else they carry (bare hands if nothing), and shoots again once clear. Each change is said once, as it happens (\"Too spent for a bolt: ... takes up the sling\").")
			lines.append("\n[b]The grip follows the stance[/b]: of what you carry, Protect takes up a shield and a one-handed weapon (a spear), Aggressive the heaviest blow (an axe, both hands), Subdue a club to stun with, Defensive reach and a shield. A weapon that hits harder than bare fists is always taken over them, even if it leaves no hand for the shield (an axe, two-handed): fists only if you choose them (Unequip).")
			lines.append("\n[b]Fighting together[/b]: with friends about, everyone fights as one of a group, by their intent and their nature, and you count as one of the side (they cover you and strike what you strike). [b]Aggressive[/b] doesn't take on more than one foe alone: it waits for a friend on the move beside it or one already hand to hand, then presses (the bold sooner; alone only when clearly the stronger). In a formation the formation decides when they go in instead (see Formations). [b]Protect[/b] watches over the most exposed of the side (the hurt, the frail, a shooter, anyone pressed by two), stands between them and the foe and goes for whoever comes at them. [b]Shooters[/b] (and the timid) step behind a friend as a foe closes, so they keep shooting rather than being caught. [b]The hurt[/b] fall back toward their side, behind a friend when they can, and Defensive fighters step up to a friend close by who is hurt or outnumbered (the caring further, and for anyone). The side tends to strike the same foe, whoever is on the most exposed of them, except Subdue, which spreads out to beat each in turn. Nobody walks through a foe; they go round. A side down to half that still outnumbers the foe doesn't lose its nerve. Bands fight together the same way. [b]Coming to attack[/b] (a band, raiders) into archers or casters, a side doesn't walk up a few at a time: those who fight hand to hand gather out of the shooters' reach and then go in together, at a run; a timid or outmatched one waits out of reach for the defenders to come out, but not for ever.")
			lines.append("\n[b]Personality[/b]: everyone has two traits (on their Talk sheet: tap one for what it means; yours, picked when you were made or earned from what you do, on your Character sheet: see Your nature). The bold go in hard, the caring stand by their own, the timid keep out of harm's way; the curious and the ambitious may set their hearts on a spell and seek out a caster until they're friends, and the lessons follow. The solitary are soon used to being alone, and a crowded house or a lot of talk wears on them.")
			lines.append("\n[b]Everyone has a stance of their own[/b] (their Talk sheet shows it, and their traits, only once you're friends or partners: a stranger's ways aren't known to you), chosen to fit who they are: the method they're best at (Strength, melee skill, and hard work at the forge or with timber for close quarters; Dexterity, ranged, and hunting with a sling; Willpower and magic with a bolt), and an intent from their nature (the bold go in hard, the caring stand by their own, the steady hold their ground, the frail run). Their Talk sheet says how they fight; tap it to ask them to fight another way. They refuse what they can't do, a way well below their best (\"That's not how I fight\"), going in hard without the nerve, or anything from someone they don't think well enough of. What they agree to stands until they can't, or think badly of you.")
			return "\n".join(lines)
		"remedies":   # 0.46 (sim/systems/remedies.gd, poison.gd)
			var rl := PackedStringArray(["Someone taught medicine can brew remedies at a lit fire (Do → Craft, under Medicine), and grows in medicine by it. A berry cordial comes with the teaching, so a new healer can brew one at once: berries and water over a fire. The rest are learned. Anyone can give one: drink it yourself from Do, or give it from someone's Talk sheet. A good or fine dose (from a skilled healer) works a quarter or a half better.\n"])
			for id in defs.listed("items"):
				var rd: Dictionary = defs.get_def("items", id)
				if not rd.has("remedy"):
					continue
				var rp := ""
				for pid in defs.listed("processes"):
					var pd: Dictionary = defs.get_def("processes", pid)
					if pd.outputs.any(func(o): return String(o.item) == String(id)):
						rp = "Medicine %d" % int(pd.get("requires", {}).get("skill_level", 0))
				rl.append("[b]%s[/b] (%s): %s" % [rd.label, rp, PlainNotes.of(String(rd.get("notes", "")))])
			rl.append("\n[b]Where the makings come from[/b]: berries, water, and eggs; woundwort from the meadows (Do on a meadow); and the rare berries some bushes bear now and then while you pick berries (emberberries in summer and autumn, bloodberries in spring and summer, and moonberries in autumn): a few bushes bear each kind, always the same bushes, and only some of the time. Their cards in the Almanac say so.")
			rl.append("\n[b]Healers still matter[/b]: a healer treating a fever in its first three days ends it, and nobody dies. Untreated, a fever kills some even of the nursed; a cordial, a posset, or better a fever draught (which needs emberberries and Medicine 2), given each day from the height of it, saves most of them. A remedy is for when the healer is too late or too far.")
			rl.append("\nRemedies are worth far more in trade to someone they'd help.")
			rl.append("\n[b]Remedies keep[/b]: a brewed dose never spoils, so a shelf laid by in summer still serves in winter.")
			rl.append("\n[b]In a fight[/b]: anyone carrying a healing draught who falls below half their HP drinks it there and then, instead of a blow or a step, and gets back %d HP (more for a good or fine one). You don't have to do anything: you drink it as anyone does. Out of a fight it does nothing that rest won't." % roundi(float(defs.get_def("items", "healing_draught").get("remedy", {}).get("hp", 0))) if defs.has("items", "healing_draught") else "")
			rl.append("\n[b]A dose in hand[/b]: a healer who carries a fitting remedy as they treat (for a sickness a cordial, posset, or fever draught; for a hurt a salve or poultice) can still treat it half as late again, and a sickness so treated is over in half the time; the dose is used.")
			rl.append("\n[b]Without a healer[/b]: traders from beyond the map always bring a few doses to sell.")
			rl.append("\n[b]Poison[/b]: a darker use of medicine, known to very few (it is said the hermit is one), taught only to a healer of Medicine %d they think the world of, or learned from a poisoner's notes found in a ruin, which reading uses up. Deathcaps (found now and then among the mushrooms of some woodland spots in spring and autumn, most often in woods on a stream's bank: forage mushrooms there) brew into a vial that coats a blade or sling-stones for three blows (each a little deadlier, the struck sickened), or poisons a store or a well for two days. Poisoning is a day's retching and two wracked: it rarely kills anyone not already weak. A charcoal draught purges it; a healer treats it. Seen poisoning a household's store, you are hated; unseen, suspected if you were about. Villagers who know it and bear a deep grudge against another household now and then poison its well or store, and if you're close you may see it: tell the village's head (they throw it out before anyone falls ill, and the poisoner holds it against you), confront the poisoner (a bold one may come at you; the rest may lose the stomach for it), or say nothing." % int(Poison.LEARN_MEDICINE))
			return "\n".join(rl)
		"injuries":
			var lines := PackedStringArray(["A critical hit can leave a lasting injury: what each does is in the Almanac (Menu → Almanac → Hurts), once you've had it."])
			lines.append("\nSomeone who knows medicine treats an injury in time (\"Ask for treatment\"); too late, it has set. Strength lost to wounds comes back a point a day.")
			lines.append("\nWith no healer near: a bloodberry salve closes a fresh cut outright and keeps a broken bone or a torn leg clean twice as long for a healer (it never sets one); a woundwort poultice keeps an injury and speeds a cut's healing (see Remedies and poison).")
			return "\n".join(lines)
		"wolves":
			return ("Wolves come in autumn and winter, in packs, hungry; deer, rabbits, and the odd boar in the warm months (wolves hunt those too, and a feral goat or hen out on its own). A wolf won't hunt anyone inside a settlement, inside walls, beside a lit fire, or in company of two others, and gives up on someone who gets there: " +
				"the woods are the danger. Packs don't come up in the inner half of a village's border (see Borders and draw). Go armed, or not alone. Unarmed against a wolf is a bad fight; a spear and a hide cloak make it a fair one. Near a strong village (many grown people, well armed) the packs are bigger and come oftener, and a pack of more than three hunts company it outnumbers two to one. A pack keeps together behind its leader, and when the leader goes for someone the rest come too.\n\nA kill yields meat and hide into the hunter's pack. [b]Sharing the kill[/b]: bring a deer's or a boar's meat home to your household's store and your housemates think the better of you for it, once a day.\n\n[b]Herds and the hunt[/b]: wolves go for the easy meal: a beast asleep first, then the young. A herd set upon wakes and runs together; a kind that stands at bay (a boar) turns on the wolf instead, and a wolf set upon by two at once may lose its nerve. Wolves let a herd be while it stands guard together, unless the pack is big. Out in the wilds a lone beast is taken far oftener than a big herd, and a herd that loses one moves off to new ground.\n\n[b]Night[/b]: deer, rabbits, boar, and feral herds sleep from dusk to dawn; a fed wolf lies up through the middle of the day. A sleeper doesn't hear you until you're close (closer still for a good hunter), and a sleeper set upon wakes a moment late and can't dodge the first shot or blow. Feral herds huddle together at night, closer still in the cold or with a wolf about, and only lie down once huddled.\n\n[b]Strays[/b]: now and then a stray dog turns up in the meadows, wary like a deer. With something meaty in your pack it only backs away slowly when you come close, so stop a few tiles off and toss it some (raw or dried meat, raw fish) from its sheet: it thinks better of you each time, and once you've fed it, it lets you near. Fed, it stays about where it was fed, and when hungry it creeps up to a store near there to steal meat or fish, running off if anyone comes within a few tiles. A stray cat fed at a taming does the same. At 20 it stops running from you; at 60 it follows you, keeps at your heel and goes for whoever attacks you. Feed it each day: unfed, it thinks less of you, and below 25 it goes its own way. Villagers befriend strays too, feeding one from their stores until it follows one of them home.")
		"magic":
			var lines := PackedStringArray(["Magic is a taught skill with a price. Find someone who knows it (at first, perhaps only a hermit far from the villages), befriend them, ask to be taught magic, then ask for each spell they know as a lesson. Once you have the skill you can also work spells out alone (Experiment), the first one hardest.\n"])
			lines.append("What each spell does and costs is in the Almanac (Menu → Almanac → Magic), once you've met it.")
			lines.append("Every spell gives off its own light, easiest seen at night: a firebolt leaves a trail of embers, a frost shard a glitter of ice, a thunderbolt a white flash; healing and tending the land glow green, a ward shimmers, an aura held rings its holder, the hollow arts glow a sickly purple. What it holds glows while it holds: a kept store, a quickened field, and anyone carrying an enchanted thing shows a faint glint in its colour (a piece they wear or hold glows on them, where it is).")
			lines.append("\nLearning a spell permanently makes one need run down faster; casting it drains a need at once, and over-casting can drop you where you stand. " +
				"Utility spells are cast from Do (a mend or a knit for someone hurt beside you is there too, by their name, as on their Talk sheet); a bolt is the Magic method in a fight. Spells pass person to person, and die with their last practitioner.\n\n" +
				"[b]Working a spell out alone[/b]: once you know magic and a spell, the Cast tab of Do offers \"Experiment\". You don't choose the spell: what you lack steers what you reach for, so someone worn out tends toward a spell that draws on rest, someone cold toward one that draws on warmth (the button says where you most likely lean, and what that would cost you, before you choose). It takes 4 hours by a lit fire, and the odds rise with your Magic and the spells you know, though it never comes easily. The spell's lasting price is yours whether it works or not: for good if you learn it, for a season if you fail, after which it wears off, and an attribute point it took comes back. Three days between attempts. Knit can't be worked out: it must be taught.\n\n" +
				"[b]Knit[/b] mends an injury that has set, even a lost eye, on someone beside you; the knitter bears that hurt for four days. Ask a knitter who thinks well of you; one who thinks very well of you may do it unasked. [b]Ward[/b] takes 2 off every blow for a short while: Protect with the Magic method wards the friend under attack before throwing bolts.")
			lines.append(_magic_tree(defs))   # 0.42 (M)
			lines.append(_weaving_words(defs))   # 0.64: unweaving, dispelling, laying to rest, auras
			lines.append(_witchfyre_words(defs))   # 0.90
			lines.append(_oaksinging_words(defs) + _oak_lantern_words(defs) + _thornwall_words(defs))   # 0.95; 0.98 (oak_lantern); 1.1 (thornwall)
			lines.append(_land_balance(defs))   # 0.50: magic's price on the land
			lines.append(_spellcraft_words(defs))   # 0.82: spells that grow, and cooldowns
			return "\n".join(lines)
		"dark":
			return ("The [b]hollow art[/b] pays a spell's cost from someone else: with it, the Cast list offers each spell paid by anyone within two tiles, and their need drains instead of yours. " +
				"It is taught only to someone the teacher trusts deeply, and learning it makes belonging harder to satisfy for good: company gives you less. It can never be unlearned, and since every god holds it taboo, no god will have you once you know it: whatever god you follow leaves you.\n\n" +
				"The victim feels only a symptom (\"You feel suddenly chilled\") and knows no name. Anyone awake within four tiles of the caster sees it and thinks far less of them (a friendship can end on the spot). " +
				"Someone drained twice with the same person near both times grows suspicious. And in a bad spell a hollow caster draws on whoever is nearest: family and housemates too. " +
				"That is the spiral: loneliness, bad spells, harm, loneliness.\n\n" +
				"[b]The undead[/b]: one spell is never taught. Someone who knows the hollow art can try to work out how to raise a thrall alone, and the seeking costs dear: belonging and warmth run low faster, and it may cost Strength. Won, that is for good; failed, it lasts a season. Raising costs a great deal of rest and warmth. Cast over a body dead three days or less, it rises bound to its raiser: needing nothing, at their heel, fighting for them, and drawing on their rest each day. Anyone who sees it done thinks far less of them. When the master dies, the thrall turns on the living.") + _hollow_words(defs)
		"death":
			return ("When your character dies the world freezes. After a moment their life is looked back on, a page a tap: how it began, the people who mattered, what they learned and lived for, their fights and deeds, how it ended, and what they knew. Then \"The village will outlive you\", and back to the title. Past it, Begin again: make a new character (see New characters), or take up the life of anyone who could carry on (anyone who has lived %d days in your village, in the village an earlier character of yours lived in, or in the household of a partner, parent, child, or friend of yours, wherever that is: the world goes on from where they live). The dead get an obituary and a life story. Closed in the middle, the game comes back where it was: to the life pages if they weren't finished, else to the title, then Begin again.\n\n" +
				"Home outlives you. Everything you built, stored, planted, and taught stays; what nobody learned is lost.\n\n" +
				"[b]Graves.[/b] Burying the dead is a household chore. At the day's turn after a death the household lays a grave in its burial ground (a little way outside the village, off the paths; nobody builds on it, and when it's full it grows by another plot beside it): a headstone if the stores hold %s, else a wooden marker, which takes only an hour's work. " +
				"It is on the chore board; whoever is free takes it on, and you can work on it too (Do, beside it) or ask someone to see to it. When it stands the body goes and the grave has their name: tap it for who lies there, their story and their family; what they carried goes home, and whoever held them dear is eased by it. " +
				"You can lay someone to rest yourself (tap the body), or every body around a place at once (Do → Lay the dead here to rest). A body nobody comes for is taken by the wild after %d days; a grave its household began that nobody is left to raise is given up after a few days, and the body is seen to like any other. " +
				"You can raise the grave right where they lie instead (tap the body → Raise ... here, where they lie): one begun for them in a burial ground comes to them, with its stone and the work done on it. " +
				"Or bury them where they lie, with no marker (tap the body, or Do beside it: an hour's digging): the body is gone and nothing shows where. Get there first and a grave begun for them elsewhere is given up, its stone back in its household's stores. " +
				"Graves can be moved: tap one → Pick it up, walk (slowly) to where it should stand, and Do → Set it down. They are never taken down. " +
				"[b]The burial ground's marker[/b]: a tall carved stone cross stands on the middle of each village's burial ground. Tap the marker for whose ground it is, how many graves it holds, and how many are free; while its sheet is open, the ground kept for the dead is drawn round it, a faint wash of turned earth with a low kerb of stones. The head of the village can move the whole ground, every plot of it: tap the marker → Move the burial ground, tap where the marker should stand (the whole ground shows: green where it can go, and red where it can't, with why), and tap there again to plan the move. A ground that grew by more plots comes together as one at the new spot. Moving it is work, like building: %d hours, and %d more for each grave, shown on the map as a plan with the new ground pegged out. The village works on it as on any plan, and you can too (Do, beside the new marker); when the work is done the graves go, the dead under them too. Tap the marker to see the work left or to call the move off (the work done is lost); and if something comes to stand on the new ground before then, the move comes to nothing. The new ground follows the same rules as the old: open grass or woods (not water, rock, paths, or a berry thicket), away from the village and its buildings, and not too far from it. Nobody else can move it, and nobody takes it down.") % [int(defs.config.succession.min_days_at_home),
				_inputs_words(defs, "headstone"), Graves.WILD_DAYS, Graves.MOVE_BASE_HOURS, Graves.MOVE_GRAVE_HOURS]
		"newcomers":
			return ("\"A new character arrives\" (Begin again, after a death or from Menu → New character): Make a new character on the pages your first character was made on: a name (one from a naming culture is suggested, Suggest another gives the next culture's, or type your own), their people, how they look, what they live for, and their god (or none). They come with a bag and a few skills. [b]An apprenticeship[/b]: once they're made (and after the dream, if they dream first: nothing done in the dream comes back with them), they choose what they were apprenticed in, any skill they have none of or the hollow art: that skill at level 1, a first use of it (a first recipe, plan, or spell where one has to be learned), word in the News of someone who knows it well, and the title (\"apprentice oaksinger\"), which grows with that skill (to \"oaksinger\", then \"master oaksinger\"), until a reached aim gives a better one. The hollow art warns first: their god leaves them, and no god will have them. Choose for me picks as a villager would. Children coming of age take an apprenticeship too, by their leanings, what their household lacks, and their parents' trades. Then choose where they start. [b]A village of this land[/b]: any village on the map, the one your last character called home first. Each is a row: its people, its days of food a head and a bed (or, with none free, the tent you bring), then its ways and, in red, its dangers (food or firewood short, a band near, raided lately, sickness, the land strained, no friend to magic); hold one for the whole card. You arrive as one of its people with a bed, but new: nobody there knows you yet, you have no years there (you can't yet take on what someone leaves), and a village nobody lives in is yours to settle. The old character stays on, living their own life. [b]A new land[/b]: on a world of many lands, a land your line has never lived on, the nearest first (its villages and people from what is known of it). The land is made first, a minute or two's wait, once; then its villages are on the same picker as here, and they arrive at the one you pick, one of its people with a bed, and it is home. Back on that picker (or the game closed) leaves everything as it was before. The land left, and everyone in it, stays as it is until one of yours goes back. Either way a newcomer knows only their own corner of the map, and starts their own book of the villages (Menu → Realm) and their own rumours of places to find, from what they themselves have heard; the almanac is the family's and goes on. What the one before knew is kept, not lost. A new world's first character chooses the same way, from a card for each village.\n\n" +
				"[b]A couple in every village[/b]: every village but the hermit's has at least one couple of an age to have children, so each has children of its own.\n\n" +
				("[b]Asking to move in[/b]: someone who wants to move to a village that has a head asks the head first. A villager head says yes as they think of them (always to kin or a friend); when you head it, a card asks you: take them in, or turn them away (they think a little less of you, and don't ask there again for %d days). Left unanswered, they look elsewhere. A village nobody heads takes anyone.\n\n" % Welcome.REST_DAYS) +
				"[b]A village nobody lives in[/b] is anyone's who reaches it: a stranger passing through one with a bed standing free moves in at nightfall rather than sleep in the field (until then its stores and strays are still nobody's) and keeps it as any villager would, and so can you (Do → Settle here, standing in it; your old home is left behind).\n\n" +
				"[b]Every village is a village[/b]: the one you started in is like any other, with a name of its own, and nothing about it is yours alone except that you live there. A new world begins in a village like any other, of one of the land's kinds, among people who don't know you yet: you arrive as a newcomer and join them, and they choose their head as any village does. Wherever you live is home: its chore board, its household, its petitions when you head it, who asks you for help and the away card all follow you. Move by asking someone elsewhere if you could come and live with them (Talk), or settle a village that stands empty. [b]Naming[/b]: a village's head can rename it (a village nobody heads, anyone who lives there): tap one of its huts, then Rename on the chore board.\n\n" +
				"[b]Crowded villages send people away[/b]: a village of more than %d is crowded, and a big one short of beds, food, or work about it feels it too. Day by day that wears on its people's wish to stay: less for those fond of the people they live with, who have lived there long, or who think well of you; more for anyone wanting more than home gives. When it is too much a household sets out, in spring or summer: a couple, their children still growing up, a young son or daughter, a close friend minded to go too, or someone alone. Partners, and parents and their young, never part. They settle a village standing empty, or found one of their own on open ground with water, woods, and reeds near (named, with their share of the food and seed). Founders arrive with nothing built: they camp in a lean-to over their bundles and build their first hut as anyone builds one, from poles and thatch and hours of work (a lone founder takes a couple of weeks); a group too many for the hut's beds keeps the camp until another roof goes up. If nobody is left there before it stands, or it still isn't up after %d days and they give up and go back, the land is empty again. When there is no room left on the land, or the world is full, they go to the city beyond the map for good; as the world fills, fewer children are born and fewer people come from beyond the map. Your own household never goes without you: your partner, your parents, your children, and anyone who sleeps under your roof. Anyone else at home may, and you'll hear of it. Their houses stay for those who are left, and the animals stay with the village." % [int(defs.config.exodus.soft_cap), int(defs.config.exodus.get("give_up_days", 0))])
		"far":
			var far: Dictionary = defs.config.far
			var hard := PackedStringArray()
			for cid in far.conditions:
				hard.append("%s in %s" % [String(far.conditions[cid].label).to_lower(), String(far.conditions[cid].season)])
			return ("The map is not the world. Beyond its edges lie %d to %d other settlements, each a few days down the east or the south road, each with its own weather, harvest, and people (each is a village on the map that way: see The world beyond the edge): " +
				"grain country, weavers, a forge town, hill hunters, a market town. They are the same ones for as long as this world lasts.

" +
				"[b]Traders[/b] come up the road from them, more from a place with plenty and few in winter: they call at the villages nearest the road, then at your home, stay %d hours at each and go back the way they came. " +
				"Tap one → Trade, as with anyone, but a trader values things as their [i]home[/i] does: what it makes is cheap from them, what it wants is dear to them, and a trader from a famine pays dearly for food. " +
				"In the villages they deal with the store themselves, so a village can gain iron or lose its spare grain while you're away. They leave your store alone.

" +
				"[b]Hard seasons[/b] happen out there too (%s). A hungry place loses people; some come down the road and are taken in where there's a bed and food to spare. " +
				"[b]Word[/b] of all this reaches you only by travellers: while one from that place is about, or for %d days after one came.") % [
				int(far.count[0]), int(far.count[1]), int(far.trader.stay_hours), Words.or_list(Array(hard)), int(far.rumour_days)]
		"world":   # 0.79 Here Be Dragons (sim/systems/atlas.gd)
			return ("The land you walk is one map of many. The world is %d maps around and a few deep: keep going east or west and you come round to where you began; past the top row and the bottom one is the world's end, and nothing lies beyond.\n\n" +
				"[b]Going on[/b]: walk off any edge and you are asked if you want to go on. A short wait, and you are at the matching edge of the next map. There is no road to follow and no journey to sit through.\n\n" +
				"[b]By water[/b]: at the helm of a boat out on the water, sail, or pole off the edge and the boat goes on with you, everyone aboard, and its hold too; you come in on the nearest water at the matching edge of the next land (on a land with no water there, the boat is run up on the bank and you step ashore). The rivers of every land join, so a boat can always find its way to an edge.\n\n" +
				"[b]What comes with you[/b]: your pack, the people of your band or following you who are within %d tiles, and the animals at your heel or that you lead. Everyone else stays where they are, and the land you leave stands still: nothing happens there until you come back. Then its days are lived through, up to %d of them, and the card tells you what happened while you were away: the raids, the war parties, and who died in them, too.\n\n" +
				"[b]While you're away[/b] you are only away, not gone: your bed, your chest, and what's in it wait for you. If you head your village, someone stands in for you, as when you take a band: they decide what comes up, change no settings, and send no war parties, and the village is yours again when you come back.\n\n" +
				"[b]A new land[/b]: the first time you go somewhere it is made from what was known of it (its villages, their people, what they make, how well fed they are) and then lives through its " + Atlas.lived_words(defs) + " at once, so it has fields, graves, and stories of its own. That takes a minute or two, once.\n\n" +
				"[b]What you know goes with you[/b]: the Almanac is one book for every land, and what you find anywhere goes in it. Each land's map is your own: a land you have never been to is blank until you walk it (or read a map of it), and one you come back to is as you left it. Obituaries, Fights, and History show the lands you have been to as well, each line with its land's name; a life story stays with the land they lived in.\n\n" +
				"[b]The far places[/b] down the east and south roads are villages on the maps that way: you can walk to them, trade, settle, or burn them. What happens to them there is what the traders' homes become.\n\n" +
				"[b]Home[/b] is where your home is. Stay on another map, move in somewhere there (as anywhere: Talk → Ask to live at, a second tap to be sure) and that is home now; the old one lets you go when you are next there. Menu → Leave home makes you a wanderer.\n\n" +
				"[b]Leave band[/b] (Talk → Band, on another map than theirs): those who came with you go back without you, each to their own home, and are there when you next are.\n\n" +
				"The World map at the top of the land map shows the world on old parchment: where you are (ringed, with a dot), home (ringed green), each land you have been to drawn small from its real ground as you last left it (woods, meadow, water, and rock where they lie), and the lands you have not been to blank. The lands are drawn by their climate: the cold far north and south in winter, the temperate lands in summer, and the hot middle of the world sun-baked. Under it is this region's own map.\n\n" +
				"[b]Climate[/b]: the top and bottom rows of the world are cold, the middle row of a world five deep is hot and prone to drought, and the rows between are temperate. Going north or south changes the weather you live in.") % [
				Atlas.COLS, Atlas.PARTY_REACH, Atlas.CATCH_UP_MOST]
		"history":
			return ("Menu → History keeps the main points of your village, a year at a time: its founding; births and deaths; partners found and parted; people coming to live there and leaving; the big fights with bands; and alliances, pacts, and grudges made and ended. " +
				"Your story and theirs are told from the events each took part in, in parts: how it began, their mark, ties, learning, work, fights and so on; Lately, folded at the foot, is what they did most recently. " +
				"[b]Their mark[/b] is what a life changed, biggest first, in a few lines: the people they healed and the children those went on to have, the people they killed and what those had done, the food they brought in against what their village eats, the places they founded or came to and what became of them. Everyone has one, not only you, and it keeps growing after they are gone while those they touched live on. " +
				"[b]Obituaries[/b] keep the dead: each button says who, how old, of what and where they were of; tap one for their life and their family (partners, children, and theirs after them). The search box at the top finds the dead by name. [b]Fights[/b] lists every fight remembered, who against whom; tap one for who did what. " +
				"Buttons with an arrow at their left open and close what is under them. " +
				"[b]The Almanac[/b] (Menu → Almanac) is everything your people have come across: things go in it as you carry them, find them in a store, or come close to them. Its search box takes part of a name, or from three letters anything said of a thing. " +
				"[b]Families[/b]: a story, a Talk sheet, or a grave has the person's family: grandparents, parents, brothers, and sisters (half ones marked), partners, children (babies and the young at home among them), and grandchildren, the dead in grey, you in green, and the characters you played before in gold; tap a name for their story. The away card (\"While you were away\") sums up what happened at home when you've been gone six hours or more.")
		"saving":
			return ("The world saves itself while time runs and when you leave the screen, and loads at start. It is one world per phone, forever: a new build never replaces it, only carries it forward. " +
				"Each map of the world is kept on its own: the one you are on is saved often, a map you leave is written once as you go. " +
				"Menu → Export writes a copy of the whole world, every map, to the phone's Download folder; Import brings one back.\n\n" +
				"[b]Try as a new player[/b] (Menu): your world is put aside whole and kept safe, unchanged, and the game starts as on a new phone, with a new world, a new character, and every first-time card. [b]Back to my world[/b] (Menu, the title, or the end of a life in the trial) puts the trial aside with its logs and opens your world as you left it. The newest five trials are kept.")
		"pacts_defend":   # 0.69: defending pact partners, and levies (sim/systems/defend.gd); joined onto "pacts" below, not a topic of its own
			var walk := 3600.0 / maxf(1.0, float(clock.get("tile_walk_seconds", 60)))
			return ("[b]A call to arms[/b]: when a village refuses a band and it comes for them, every village bound to it is called on: its protector, its allies, and the villages it protects (they owe their protector a levy of fighters). The call goes to each village's head; when that's you, a card comes: who is attacked, by whom, how far it is, how many you could send and how long before the band strikes.

" +
				"[b]Send fighters[/b]: pick who goes from your village's grown fighters. They walk there together, about %d tiles an hour (slower laden), wait by the village's stores and fight when the band comes; away from your eyes they count in the fight by what each is worth, and they can fall. When it's over they come home.

" +
				"[b]I'll come[/b]: you go yourself. Get there before the band strikes and you fight it there, with whoever else came.

" +
				"[b]Your word[/b]: there in time, it is kept: they think the better of you and word gets round that you stand by people. Refuse, come too late or not at all, and it is broken: they think less of you, and twice broken ends the pact. If the band is driven off or goes before it strikes, nobody's word is broken; those who came still kept theirs.

" +
				"[b]Those sent to you[/b]: when fighters come to stand with your village, anyone who lives there can give them orders, on the Talk sheet of any of them or under Menu → Your band: [b]Follow me[/b] (they keep with you, come out when you go out against the band, fight beside you and take their place in your formation; Wait, Make camp, and Free time keep them by the spot, Feed yourselves has them eat and gather near); [b]Defend[/b] (what they came to do: wait by the stores and fight when the band strikes; they come under it); [b]Go home[/b] (they leave; their village kept its word, and is not blamed. Sent home before the band strikes, they think a little less of you for the wasted walk). Other heads take the help sent them out with them when they go out against a band.

" +
				"[b]Other heads[/b] answer the same way, by their nature (the bold come themselves, the timid stay home), how they think of the village, what they owe it, the odds, and whether they could get there in time; and they really send their people. A village with a band of its own coming keeps its fighters home.") % [
				roundi(walk)]
		"trouble":   # 0.39: the storyteller (sim/systems/story.gd, petitions.gd); 0.50: every place, by what it has (trouble.gd, grudges.gd)
			var tc: Dictionary = defs.config.trouble
			return ("[b]Every place draws its own trouble[/b], yours and every village's, by what it is known to have: what is in its stores and its people's packs, as word of it spreads, and more the more people it has. There is no ceiling: a place twice as rich draws trouble more often, and a far village is raided as surely as your home. A palisade or a watchtower keeps some of it away before it starts. " +
				"After something big a place has a quiet stretch, and trouble the world makes on its own near it (a raid, a band, wolves) buys some quiet days too.\n\n" +
				"[b]Who answers[/b]: each place's head (whoever founded it, while they live, else whoever has lived there longest; one far better thought of can take over). When that's you, the asking comes to you (a petition, waiting at the top of Talk); anywhere else the head decides by their nature (the bold fight, the timid pay, the caring guard their own), the odds, the cost, and old grudges, with the very answers you'd have, and the same things come of them.\n\n" +
				"[b]Word comes first.[/b] A band seen making camp, a reeve on the road, a sickness at a neighbour's: the place's people hear of it, and so do you when it's your home or you're near (Menu → News keeps it); the asking comes the next morning. A place with a band camped against it sends to its neighbours for help.\n\n" +
				"[b]Petitions[/b] wait about %d hours. Leave one unanswered and that is an answer: a refusal. An answer takes two taps: the first asks \"Pay them off? Tap again\", so a slip of the thumb decides nothing. Taking a building down, stealing, attacking someone, letting a partner go, taking a thing apart, settling elsewhere, and leading people out ask the same way.\n\n" +
				"[b]How many come[/b]: a band is sized against the fighters of the place it comes for (each grown person counted by the weapon, armour, or bolt they'd fight with), and more against a place rich for its size. Against a well-armed place, half carry spears.\n\n" +
				"[b]A greedy band[/b]: well fed, camped near. Pay goods worth about %d%% of what the place could lose and they go (but word gets round that you pay, and more come); refuse and they come for the stores, boldly: most by day, a bold leader within a few hours, others later, and only a cautious one waits for the night (you don't know which). Once you have refused, you may go out and strike first at their camp: nobody holds that against you. Beat them off and word gets round that you fight, and fewer come.\n\n" +
				"[b]Lead them out[/b]: once a demand is refused, the band's card (it opens after you refuse; Do → Here; a Talk sheet of one of them) has Lead them out, with how many would come and your odds. Your household's grown fighters come: not children or the old, not anyone badly hurt, laid up, or asleep, nor anyone whose stance is Flee. They keep near you on the way, and when you attack (or the band sets on any of you) they fight too. Anyone of the household who wasn't with you can still be taken on where you stand (their Talk sheet: Help me: join my band), asleep or not: woken by the asking, they come. When the fight is over, or you tap Go home, they go home. A band beaten (half of them down) or scattered (half down or run, or its leader killed) before it strikes doesn't come at all; one only bloodied, still holding, may. Heads of other places do the same against a band they refused when the odds are good for them: the bold sooner, the timid only far ahead.\n\n" +
				"[b]Holding them off[/b]: a place that has refused a band posts a watch: its best fighters take turns by the stores, by day while the band is expected and through the night (you can stand there too), and the rest stay near home, armed, until it's over; then they go back to work. Anyone awake by the stores turns a thief back. Away from your eyes a raid is settled by the numbers: the fighters awake (by day all of them; by night the guards at full, the rest roused from sleep or, forewarned by a watchtower or the band's own demand, ready), each stretch of [b]palisade[/b] at home making them count for more (Build), a [b]ward[/b]-caster covering a few of them, the head fighting among them, and neighbours who came when asked. People die in these on both sides. A stout store (a stone storehouse, a stone house) keeps part of what's in it from a raider in a hurry.\n\n" +
				"[b]Grudges[/b]: a band driven off goes away hating the place (and whoever refused it), gathers men, and comes back for a blood price, more of them each time it is driven off without its leader falling. Pay it, or kill the one who leads it, and it's over; left alone it cools. People hold grudges too: kill someone and their partner, parents, and children hold it against you; catch a thief and they hold it against you; rob a household and its head holds it against you. A hot grudge is acted on: a raid on your household's store with friends, a band turning on your village, a fight between housemates. Make it right from their Talk sheet (goods worth the heat of it, taken by how they think of you), beat them in a fair fight, or wait for it to cool.\n\n" +
				"[b]A reeve[/b] from a strong place beyond the map asks dues. Paid, that place thinks the better of the village (its traders come oftener and deal kinder); refused, it thinks less, and men may come for it within the week.\n\n" +
				"[b]A plea[/b]: someone from a place in a hard season begs food. Give it, or a little, and they remember (a gift may follow); turn them away and they think less of you.\n\n" +
				"[b]A fugitive[/b] asks shelter. Taken in, they live and work with the household, but whoever hunts them soon camps near: hand them over (the household won't forgive it easily) or refuse and be raided.\n\n" +
				"[b]Sickness[/b] is no longer the storyteller's to send: it travels on its own, by real contact, and comes most to crowded, busy places (see Sickness).") % [
				Petitions.HOURS, roundi(float(tc.demand_share) * 100.0)]
	return ""


## 0.42 (M): the shape of magic, from the data: which spell builds on which, what each bolt
## is paid in, and the spells that reach into the fields, the beasts and the map.
## 0.48: the feral herds, from the data.
## 0.54: Villages and their ways, from the data (config themes).
## 0.62: the tent and the raft, from the data.
static func _travel_words(defs) -> String:
	var boats := ""   # 0.77: the longship and the coracle (sim/systems/rafts.gd)
	if defs.has("structures", "longship") and defs.has("structures", "coracle"):
		var ld: Dictionary = defs.get_def("structures", "longship")
		boats = ("\n\n[b]A coracle[/b] carries one, like a raft, but it holds a heading as a longship does, so it takes more to make: poles, hides, and rope.\n\n" +
				"[b]A longship[/b] is the big one, and wants its plan: taught by someone who knows it, worked out beside a standing one (a raiders' ship run up on a bank will do), read from a written plan found in a ruin by the water, or bought from a market town's trader. It carries %d: whoever boards it takes the helm, and your band, following you nearby, comes aboard with you. Do → [b]Take … aboard[/b] brings someone else beside you along, if they are of your household or your band and think well enough of you. It is three tiles long, and only its middle, where you stand at the helm, has to keep to the water. Your crew ride with you, step off when you do (or Do → [b]Let … off[/b]), and can't steer. It has a small hold: Pack shows it while you're aboard, and it goes where the longship goes.\n\n" +
				"[b]Set a heading[/b] (Do → Set a heading…, at the helm of a longship or a coracle) and it steers itself: pick north, south, east, or west, run time, and it follows the water that way past the bends, never running aground. Where the water forks it takes the branch nearest your heading; it stops where the water ends, where it can't choose between two ways, at the edge of the map (it asks if you want to go on to the next land), or if something is in the way, and says why. The pad takes the helm back at any time.\n\n" +
				"Every boat passes under a bridge and over a ford's stones. Bands camped by the water build longships too, and raid by them (see Raids).\n\n" +
				"[b]Your dog[/b] comes aboard any boat or oxcart with you if they're near, and rides in your lap, so they take no one's place. They step off when you do, and on a longship, a hungry dog eats from the hold.\n\n" +
				"[b]Whose a boat is[/b]: a boat is the household's that built it (or the band's). One left with no owner living belongs to the village it lies in or beside, and anywhere else it's anyone's: board it and it's yours. Someone else's says [b]Steal the …[/b], and asks again before you do: whoever of them sees it thinks far less of you and spreads the word, and a bold one may come at you. A boat taken is yours after; those it was taken from may take it back.") % int(ld.raft.get("crew", 1))
	var cart := ""   # 1.5 (sim/systems/oxcarts.gd)
	if defs.has("structures", "oxcart"):
		cart = ("[b]An oxcart[/b] carries far more than a handcart: %d kg. Build one, lead a grown cow of yours to it on a rope, and Do → [b]Hitch a cow[/b], then [b]Drive the oxcart[/b]. " +
				"It keeps to open ground and roads: woods, rock, water, and fords all stop it, so a village past any of them wants a road or a bridge first. Along a road it goes at a walk, over open ground half as fast, and slower the more it carries. " +
				"Beside it or up on it, Pack has a [b]Cart[/b] tab to load and unload it, next to the tab for the building you're parked by. Trading near it, or leaving goods with a stall keeper, you deal straight from what it holds. Its cow grazes wherever you stop on grass, spring to autumn, and helps herself to hay or oats out of the cart, on the move too: load hay for winter, about three a day. Hungry, she pulls at half the pace, and a day she pulls she gives no milk. A full cart takes about half as long again as an empty one. Villages build them too: a trader with more than a handcart's load takes the oxcart, and one left on the road is fetched home after a few days.\n\n") % int(defs.get_def("structures", "oxcart").raft.carries)
	return (cart + "[b]A tent[/b] is made at Craft (a hide tent anyone can make, a better one once you've learned how), or bought from a trader, and carried in the pack. Do → [b]Pitch the tent[/b] puts it up where you stand, on open dry ground with nothing built there. " +
			"It is a bed out of the wind and the rain, a little warm, though less so than a hut. It has [b]no hearth[/b]: build a campfire beside it if the night will be cold. " +
			"Its door is shut to anyone your household's doors are shut to. It is nobody's home and no village's building: pitched in a village, it settles you nowhere. " +
			"Do → [b]Strike the tent[/b] packs it up again. Once its pitcher is dead it's anyone's to strike and carry off.\n\n" +
			"[b]A raft[/b] is built like any building, on the bank or in the shallows. Beside it, Do → [b]Board the raft[/b]: then the pad poles it over rivers and meres at a road's pace, your pack aboard with you. " +
			"Push it up a bank and it beaches; press on over land and you step off and walk on, the raft left beached. Do → [b]Step off the raft[/b] puts you on the bank and leaves it moored where it floats. " +
			"A raft carries one person and passes under a bridge. Anyone can take a raft wherever it was left, so the waterways are roads too: up a river, across a mere, to the next village. On foot, water is still water: only a boat, a bridge, or a ford gets you over.%s") % boats


## 0.93: naming cultures (sim/systems/tongues.gd), from the data.
static func _cultures_words(defs) -> String:
	var T = load("res://sim/systems/tongues.gd")
	var labels := []
	for t in T.ids(defs):
		labels.append(String(T.label(defs, t)))
	if labels.is_empty():
		return ""
	return ("[b]Names and cultures[/b]: a name comes from a culture, not a people: %s. Every village has one (Realm shows your own's), and its own name is in its culture's tongue. A child takes the culture of the village they're born in, so an orc born in a Norse village has a Norse name; someone who moves keeps theirs, and their children take the new village's. A village founded takes its founders'. A person's culture is shown beside their people: on their Talk sheet under their name (\"Elf · Norse\"), and yours on your Character sheet, under Who I am. Cultures are names only: they change nothing else.") % _and_list(labels)


static func _and_list(items: Array) -> String:
	return load("res://sim/core/words.gd").and_list(items)


static func _villages_words(defs) -> String:
	var c: Dictionary = defs.config.get("themes", {})
	if c.is_empty():
		return "Every village is much like every other."
	var names := PackedStringArray()
	for t in c.list:
		names.append("%s (%s)" % [String(t.folk), String(t.ways)])
	return ("Every village has its [b]ways[/b]: a mix of what it is given to, never just one thing: %s. Its chore board (tap a hut) names the strongest one or two, and why: most of all who heads it (their nature, what they live for, what they're good at), then its people, and a little its land. Ways turn slowly, so a new head turns a village over a season or so. News of a village's ways travels like any other.\n\n" % Words.and_list(names) +
		"[b]What the ways do[/b]: farmers dig more fields and put more food by; traders put by a surplus to trade and deal more keenly; fighters arm all year and keep a watch; casters cast Keep more readily and teach the old ways; miners and masons quarry, smith, and build in stone, and do finer, quicker work at the forge and the bench; hunters hunt and fish more, build in wood, and live on less; haters of magic look after their own sick; carers see to more of their sick and open their doors to people they hardly know; fishers live by the water, put food by, and dry, smoke, and salt their catch finer and quicker; herders keep beasts and put food by; weavers spin and weave finer and quicker, and deal a little more keenly; the faithful keep a day of prayer and raise a shrine to the god most of them follow (see Faith and the day of prayer). What a village makes it values less, so farmers sell grain cheaply and buy what they lack. A village's children grow up leaning to its ways, so its ways carry down the years.\n\n" +
		"[b]Buildings[/b]: anyone can build anything, but a village never raises what is against its ways: no stone in a hunting village, no standing stones among haters of magic. A village of a strong bent raises what fits it: a [b]market stall[/b] for traders (dealing there is cheaper, and traders from afar stand and deal by it, so look for them there), a [b]quarry works[/b] for miners (more stone and ore for anyone working near it; it must stand on or beside rock, an ore outcrop, rubble, or a pit, and it serves the village with a tile of it inside the influence), the yard and the butts for fighters, standing stones for casters, an infirmary for carers, a granary for farmers, a smokehouse for hunters, a drying rack for fishers, a pen for herders, and a loom for weavers.\n\n" +
		"[b]Fitting in[/b]: someone who shares their village's view feels they belong; someone at odds with it is lonely whatever their friends, wants to leave, and in time leads a group out to a village that thinks as they do, or to found one: villages sort themselves. Those of one mind come to think a little better of each other, and villages of opposed ways (magic and its haters; fighters and carers; miners and the woods) a little worse.\n\n" +
		"[b]Against magic[/b]: a village turned against magic will have no caster. Seen casting there, a caster is thought less of by each who saw it; once the village thinks ill enough of them they're told to go, and casting again or staying on, driven out: home and bed lost, and set upon if found there by day for a while after. Its land takes none of magic's strain, and spells at its people often go awry: harder to curse, and harder to heal by magic.\n\n" +
		"[b]The land about home[/b] matters too, if less: someone of the woods belongs less as the woods about home are grubbed out, a miner or mason belongs more among stone and cleared ground, and a farmer likes open fields. The Belonging sheet says why.\n\n" +
		"[b]What folk say[/b] (a hut's chore board, and Talk): each person's biggest grumble about home, in their own words (\"misses the trees\", \"doesn't like stone buildings\", \"can't abide the casting here\"), and their biggest contentment (\"loves the woods about here\"). A grumble left unanswered makes them restless to leave; a contentment holds them. Do something about one (build what they want, take down what they can't abide, clear the trees they think too many) and they'll think the better of you.\n\n" +
		"[b]You[/b]: if you head your village, its chore board lets you [b]say what it is about[/b] (\"We are farmers\"): that counts as a head's nature would, and its people's leanings still pull.\n\n" + _plenty_words(defs) + _covenant_words())


## 1.0 (sim/systems/surplus.gd): a village with plenty put by; the numbers from data/config/surplus.json.
static func _plenty_words(defs) -> String:
	var c: Dictionary = defs.config.get("surplus", {})
	if c.is_empty():
		return ""
	return ("[b]Plenty[/b]: a village with more than %d days of food that keeps for each of its people (more when a lean season is coming) gathers and dries less the more it has, and by %d days it stops. It turns its plenty to other things instead. It pays a teacher from another village in food for a lesson in a craft nobody at home has: healing, smithing, building, crafts, animals, or farming. It sends for how to build what one of its people needs, such as a forge for a would-be smith, then builds it, and raises its huts to stone houses when someone knows how. It trades food to a neighbour that is short, for coin, iron, tools, seed, or what it is building with, at a price fair to both. Your own household's stores are yours to spend.\n\n" % [int(c.enough_days), int(c.enough_days) + int(c.taper_days)])


## 0.84 (sim/systems/covenant.gd): covenants, leaving a village, challenging its head; numbers from the code.
static func _covenant_words() -> String:
	return ("[b]Covenants[/b]: every village's head sets one thing nobody does within its bounds, in keeping with how they see the world: \"Here, no one fells a living tree.\", \"Here, no one sleeps outside in winter.\", \"Here, no one casts within the bounds.\" A new head may set another. Cutting firewood or poles counts as felling too where no tree may be felled, so its people go outside the bounds for their wood. The chore board says what a village keeps, its people say so in Talk, and you're told as you come in. Anyone seen breaking it is thought less of by each of its people who saw; break it a few times and you're told to go, and if you stay, or break it again, you're driven out. If you head your village you set its covenant from its chore board, or keep none.\n\n" +
		"[b]When you head it[/b]: once one of your village has broken its covenant a few times, a card asks you: [b]Tell them to leave[/b], or [b]Let it go[/b] (they think the better of you, the rest of the village a little less). Left unanswered, it is let go. The same card comes when one of your village is seen casting where it will have no magic.\n\n" +
		"[b]Telling someone to leave[/b]: a head may send away any grown person of their village, for any reason (Talk with them, Tell them to leave, then a second card to be sure). They move out within a few days, and they and those close to them think far less of you. Heads of other villages send people away for breaking its covenant, casting where magic isn't wanted, or now and then for being thought badly of by most of the village. That can be you, if your village's head isn't you: you have the same few days to find somewhere else.\n\n" +
		"[b]Leaving[/b]: anyone may leave their village (its chore board, Leave) and go without a home until they ask to live somewhere, or settle where nobody lives.\n\n" +
		"[b]Challenging the head[/b]: anyone grown may challenge their village's head (Talk with them). The test is the village's ways: among carers, the faithful, traders, and haters of magic, a test of wisdom (its grown folk stand with whichever of you they think better of); among hunters, farmers, miners, and casters, a test of skill at their craft; among fighters, a fight to the death, with nobody stepping in and neither able to run. Win, and you head it. Lose a test, and its people think less of you, and you can't challenge again for a while.\n\n" +
		"[b]Stepping down[/b]: a head may stand down by choice (Realm, under your village: Step down as head), and the village chooses again: whoever its grown folk think best of. You stay a villager. If the one the others think best of is you, whether a head steps down or dies, you're asked first (a petition at the top of Talk): Take it, and you head the village; Let someone else, or leave it unanswered, and the next in line takes it.")


## 0.60: faith and the day of prayer, from the data (config worship, the pious theme, the shrines: 0.87, the chapel taken out).
static func _faith_words(defs) -> String:
	var c: Dictionary = defs.config.get("worship", {})
	if c.is_empty():
		return "Nobody here keeps a day of prayer."
	return ("Some people are [b]devout[/b], and some villages are given to [b]faith[/b]: they keep a [b]day of prayer[/b], one day in every %d (each village its own day; its chore board says when). Late in the morning the faithful who are free stop what they're doing and gather at the village's best [b]shrine[/b] (or, with none, in the middle of the village) for an hour and a half. The more devout a person, and the more the village is given to faith, the likelier they come. Whoever follows a god is called too, and goes first to a shrine of their own god: with much favour they leave their work for it, with little they come when there's nothing else to do.\n\n" % int(c.week_days) +
		"[b]What it gives[/b]: belonging that doesn't wait on friendships: someone new to a village, or at odds with its ways, or with nobody close, still belongs among people who pray with them. It counts most at a temple and among many, and lasts about a week. Those who pray together think a little better of each other each time, are slower to move away, and turn further toward the faith.\n\n" +
		"[b]Shrines[/b]: a village given to faith with no shrine raises a stick shrine to the god most of its people follow; the god's followers raise it to a stone shrine and a temple as they grow (see The gods).\n\n" +
		"[b]You[/b]: be at the shrine (or wherever your village gathers) when the day of prayer ends and you kept it, at home or visiting. On any other day, stand at a shrine of your own god and Do → [b]Pray[/b], once a day, for a smaller part of it. Keeping the day makes you [b]devout[/b] in time (Your nature), [b]Keep the faith[/b] is a purpose in life, and word of it gets about: thought well of where faith is kept, hardly noticed elsewhere.")


## 0.81: the six gods, from the data (config `gods`, the shrines).
static func _gods_words(defs) -> String:
	var c: Dictionary = defs.config.get("gods", {})
	if c.is_empty():
		return "Nobody here follows a god."
	var lines := PackedStringArray()
	lines.append("The same six gods are known everywhere: forces of nature, who don't quarrel with each other. [b]Religion is personal[/b]: each person follows one god or none, and a household may hold several faiths. Who follows whom comes from their nature, what they live for, and the people at home they think well of; now and then someone turns to another god, or away from all of them.\n")
	for g in c.list:
		var offers := PackedStringArray()
		for it in g.offerings.slice(0, 3):
			offers.append(String(defs.get_def("items", String(it)).get("label", it)).to_lower())
		lines.append("[b]%s[/b], god of %s. Answers prayers with %s. [b]Taboo[/b]: %s. Offerings: %s." % [String(g.label), String(g.of), String(g.answer_words), preload("res://sim/systems/gods.gd").taboo_words(defs, String(g.id)), Words.and_list(offers)])
	var sh := PackedStringArray()
	for i in c.shrines.size():
		sh.append(String(defs.get_def("structures", String(c.shrines[i])).label).to_lower())
	lines.append("\n[b]Favour[/b] is won with offerings and prayer, and fades a little each day. Walk to a shrine of your god and Do → [b]Offer[/b] from your pack, once a day; keeping the day of prayer, or praying alone at a shrine of your god, adds to it too. [b]Leaving a god stings[/b]: turning to another god, or to none, loses all your favour, and its followers who know you think less of you for a while. The Follow rows say what it would cost before you choose.")
	lines.append("\n[b]Answered prayers[/b] are real but rare: the more favour, the likelier, and an answer spends much of it. They last a few days, and often come in the night. Menu → [b]Faith[/b] lists every change to your favour and why, and waking says how it moved in the night.")
	lines.append("\n[b]Taboos[/b] are broken by what happens anyway: food left to rot, land worked bare, a fight begun then fled, hollow magic, a broken word, the sick turned away. Hollow magic and thralls are taboo to every god, and no god will have anyone who knows the hollow art. Breaking your god's costs favour, a bad mood for a couple of days, and the regard of those at home who follow the same god. Other gods' own taboos don't bind you.")
	lines.append("\n[b]The Sower[/b]: food rotting in your own pack always counts; in your household's stores only when a lot rots at once. [b]The Green[/b]: on ground worked bare, Do's gathering rows show a red Bare chip; one round there still breaks it, but a run stops before the round that would. [b]The Anvil[/b]: you are told a few hours before a promise, a pledge, or a task of yours lapses.")
	lines.append("\n[b]A shrine wronged[/b]: taking down a god's shrine displeases it, and burning one angers it. If it is your own god you lose favour (more for burning it) and it weighs on you. Its followers, and any who saw, think the less of whoever did it. A burning also turns the god against whoever set the fire for a few days, whatever god they follow: their work goes slower or yields less, or nerve or mood fails them.")
	lines.append("\n[b]Shrines[/b]: %s, each worth more to its god than the last. Followers raise them: a household with enough followers of a god and no shrine to it lays one, and raises it a level as the followers grow. A temple stands on 3 by 3 tiles about the shrine it was raised from. Only a follower can raise a god's shrine; you can lay one for your own god from Build. Each god has its stars, glowing over its shrines on the map, more of them as a shrine is raised; tap a shrine for whose it is." % ", then ".join(sh))
	lines.append("\n[b]Among others[/b]: others of your god at home add to belonging; following a god nobody else at home does takes a little from it. The godless are untouched either way. Heads of the same god agree pacts, tithes, and levies more readily.")
	lines.append("\n[b]You[/b]: choose your god, or none, when your character is made, and later on the Character sheet (Faith). Talk shows whom others follow once you know them well enough. A stranger's god is their own business.")
	return "\n".join(lines)


## 0.54.2: where the player's nature comes from, from the data (config `nature`, the traits).
## `rich`: with the help page's bold; else plain, for the Character sheet's card.
static func nature_words(defs, rich: bool) -> String:
	var c: Dictionary = defs.config.get("nature", {})
	if c.is_empty():
		return ""
	var by := {}
	for dk in c.deeds:
		for t in c.deeds[dk].traits:
			if not by.has(t):
				by[t] = []
			by[t].append(String(c.deeds[dk].many))
	var lines := PackedStringArray(["Everyone has a nature: villagers are born with theirs; yours are the ones you picked when you were made, up to two, and what you do fills any place left empty. What you picked is yours for life. The rest is earned: each thing you do adds to one side of you, and a trait is yours once it is strong and well ahead of its opposite (bold against timid, ambitious against lazy, caring against solitary). You hold two at most, the strongest. What you did long ago fades, so who you are now counts most. Your Character sheet shows the traits you hold and the ones forming (\"leaning bold\", \"a little caring\"), with what earned them; becoming known for one, or no longer, is told when it happens.\n"])
	for td in defs.config.get("traits", []):
		var t := String(td.id)
		if by.has(t):
			lines.append("%s: %s." % [("[b]%s[/b]" % String(td.label)) if rich else String(td.label), Words.and_list(by[t])])
	lines.append("\nIdle: standing about by day with nothing done while the household wants something. Steady: day after day of a good stint of work for the household; a day you couldn't work (sick, hurt, or away on the household's business) doesn't break the run.")
	lines.append("\nWhat you hold works as anyone's does: it decides how you'd fight if you let your nature choose, which purposes and lessons it leans to, what a village you head turns to, and how hard you work.")
	return "\n".join(lines)


## 0.54: life aims, from the data (goals, and the traits that weigh them).
static func _aims_words(defs) -> String:
	var Aims = load("res://sim/systems/aims.gd")
	var AimText = load("res://view/aim_text.gd")
	var lines := PackedStringArray(["Everyone lives for something: a purpose in life. The Purpose need follows how far along it they are; reaching it lifts their mood for days and earns a little regard from those who think well of them. You choose yours on the Character sheet. Villagers draw theirs by their nature and by their village's ways; yours (see Your nature) weighs nothing you choose.\n",
			"[b]A road, not one purpose[/b]: each purpose is the first step on a road of two or three. Reach a step and you go straight on to the next; where the road forks (a master of one craft, or of many; the hollow path or a healer's hands), you choose on the Character sheet, and villagers choose by their nature. You can always start on another road instead.",
			"[b]What a step brings[/b]: a title people know you by (on the Character sheet, and on anyone's Talk sheet), the regard of your village and those close to you, and something that stays with you: learning its skill quicker, more from its work, a quicker hand at it, a need that wears on you slower, or seeing further as you walk. Every step's reward is listed below.",
			"[b]The world conspires[/b]: the first few days after taking up a purpose bring beginner's luck (the work gives a little more). After that, a day that brings you closer to your purpose may bring luck the next: its skill comes quicker, the work gives more, or people are readier to offer a hand. The Character sheet says when, quietly.",
			"[b]Omens[/b]: once a day at most, while you have a purpose and something near you could bring you closer to it, a sign shows: a white stag toward a village or land you haven't seen, a glint toward a hidden cache or an old site, a hawk circling over someone to learn from or someone who thinks well of you. Follow it or not.",
			"[b]Dreams[/b]: now and then, waking from a night's sleep, you remember a dream: of the next step on your road, or of a place that waits for you.\n"])
	var rows := PackedStringArray()
	for id in defs.listed("goals"):
		if Aims.tier(defs, id) > 1:
			continue
		var road := PackedStringArray()
		var front: Array = [id]
		var seen := {}
		while not front.is_empty():
			var gid: String = front.pop_front()
			if seen.has(gid):
				continue
			seen[gid] = true
			var bits: PackedStringArray = AimText.reward_bits(defs, gid)
			road.append("%s%s" % [String(defs.get_def("goals", gid).label), (" (%s)" % Words.and_list(bits)) if not bits.is_empty() else ""])
			front.append_array(Aims.next_of(defs, gid))
		rows.append("· " + " → ".join(road))
	lines.append("[b]The roads[/b] (a fork lists both ways in turn):\n" + "\n".join(rows) + "\n")
	for id in defs.listed("goals"):
		if Aims.tier(defs, id) > 1:
			continue
		var g: Dictionary = defs.get_def("goals", id)
		var who := PackedStringArray()
		for t in defs.config.get("traits", []):
			if float(t.get("goals", {}).get(id, 1.0)) >= 1.5:
				who.append("the " + String(t.label).to_lower())
		lines.append("[b]%s[/b]: %s%s" % [String(g.label), PlainNotes.of(String(g.get("notes", ""))), (" Most often " + Words.and_list(who) + ".") if not who.is_empty() else ""])
	return "\n".join(lines)


## Maps in ink (sim/systems/maps.gd), for Plans and calligraphy.
static func _maps_words(defs) -> String:
	var Maps = load("res://sim/systems/maps.gd")
	if not defs.has("items", Maps.ITEM):
		return ""
	return "\n\n[b]Maps[/b] (Do → Craft → Map the land about here, or Map all you've seen): a map shows the land you had seen, drawn coarsely, with any hidden cache you had found marked. Easier than a plan: most come out clean even for a beginner. Whoever reads one sees that land on their map (and the caches it marks), and the map is used up. Buy one in trade, or sell yours to traders: a map is worth more the more land it shows, and most to someone it shows new land to."


## The Explorer's road and hidden caches (sim/systems/maps.gd), for Exploring.
static func _explorer_words(defs) -> String:
	if not defs.has("goals", "explore"):
		return ""
	return "[b]The Explorer's road[/b]: a purpose of its own (See the wide world), then a fork: fill the almanac, or find every village and then what nobody talks of.\n\n" + \
		"[b]Glowing cairns[/b]: here and there in the wilds, well away from any village, someone long ago left something under a cairn of stones, and nobody speaks of them. A cairn that still holds something glows: a soft blue light at night, a faint shimmer by day. Walk up to one and Do → [b]Open the cairn[/b]: the first to open it takes what it holds: coin, and a fine thing or two. Its capstone lies dark at its foot after. A map drawn by someone who found one marks it with a red cross.\n\n" + \
		("[b]Maps on the watchtower[/b]: a village with a watchtower posts its maps on it, and everyone who lives there knows the land they show: when the ground near home is picked thin, its foragers and hunters go further to good ground on the map, its traders and bands know the way to the villages on it, and false tales of ruins and ore there aren't believed. Maps posted are never taken down, only added to. What your own village's tower shows goes onto your map by itself. Post a map of your own on it, and read another village's tower from beside it. A village's [b]cartographer[/b], the one of them best placed to map, an explorer most of all and the better the hand the more so, walks out, writes maps of what they have seen, and posts them on the tower.\n\n" if defs.has("structures", "watchtower") and bool(defs.get_def("structures", "watchtower").get("posts_maps", false)) else "")


static func _feral_words(defs) -> String:
	var Feral = load("res://sim/systems/feral.gd")
	var bits := PackedStringArray()
	for kind in Feral.kinds(defs):
		bits.append({"goat": "goats on the far meadows, by the rocks", "hen": "hens at the edges of the far woods", "sheep": "sheep on the high meadows by the rocks",
				"cow": "cows on the meadows at the woods' edge", "pig": "pigs rooting in the far woods"}.get(kind, kind + "s"))
	if bits.is_empty():
		return ""
	return ("[b]Feral herds[/b]: animals gone wild live out in the wilds, far from any village, nobody's: %s, each herd keeping to its own patch of ground. Go exploring to find them, or ask people what's new: those who have seen a herd say where, and the land map marks it. Herds move, so old word may lead nowhere. They graze for themselves, have young, and keep close together, closer still at night, in the cold, and when a wolf is about. A hard winter takes some, and the wolves hunt them all year, most in autumn and winter, and a herd grown big most of all, so herds seldom grow past the size they began at; but they never die out for good. " % Words.and_list(bits) +
		"One comes over to anyone carrying what it eats (hay for a goat, a sheep, or a cow; barley or seed for a hen; roots, turnips, or barley for a pig), so walk up with some in your pack. Tame it as above: it's a little warier than an animal from an empty pen, and comes to food the more eagerly in winter. Tamed, it follows you home. Or hunt it, for the meat.")


## 0.50 (sim/systems/strain.gd): magic's price on the land, numbers from config `balance`.
## 0.90: witchfyre, from the data (sim/systems/magic.gd `fyre`).
static func _witchfyre_words(defs) -> String:
	if not defs.has("spells", "witchfyre"):
		return ""
	var hours := float(defs.get_def("spells", "witchfyre").effect.hours)
	return ("\n[b]Witchfyre[/b] kindles a fire in your own body for %s, paid in warmth (it builds on hearthglow, and can be worked out alone). You glow, and light the ground about you. " +
			"While it burns you can cook food with no fire, each cooking taking a little more warmth. " +
			"And any beast or foe that strikes you hand to hand is burned through its armour (a ward turns it).") % ("an hour" if hours == 1.0 else "%s hours" % _num(hours))


## 0.95: Oaksinging, from the data (sim/systems/oaksong.gd, data/processes/sung.json).
static func _oaksinging_words(defs) -> String:
	if not defs.has("skills", "oaksinging"):
		return ""
	var works := PackedStringArray()
	for pid in defs.listed("processes"):
		var d: Dictionary = defs.get_def("processes", pid)
		if String(d.get("skill", "")) != "oaksinging" or d.get("outputs", []).is_empty() or d.get("tree_stands", false):
			continue
		var lab := String(defs.get_def("items", String(d.outputs[0].item)).label)
		works.append(lab if lab.begins_with("Oaksung") else lab.to_lower())
	return ("\n[b]Oaksinging[/b] is a forest people's art apart from magic: it sings wood. Like magic and smithing, it must be taught; every land has someone who knows it, often in a hunting or wise village or the hermit's hut. " +
			"Anyone who knows it can [b]sing a stump green[/b] (Do → Cast, beside a felled tree's stump, not in winter): the stump becomes a young tree, as if a sapling had been planted, and grows into woods the same way. " +
			"With skill, a [b]living tree[/b] is sung into works as good as forged ones, with no iron in them and no axe: %s. Stand beside a standing tree, from spring to autumn, and sing: the tree gives the wood. " +
			"[b]The song takes the tree[/b]: where it stood is forest floor with a young tree on it, yours to tend like one you planted when it is near home; sung further off, it grows wild, slower, and frost or browsers may take it. Tend it through its first year (Do → Tend the young planting) and in two years it is woods again; leave it and it may wither. " +
			"The works come out plain, good, or fine like a smith's work, and fight like their iron kin: the Oaksung Glaive, a long shaft with a curved blade at its head, as a greatsword; the Oaksung longbow reaches a tile further than a longbow, and is lighter. These two must be learned as well: from a master of the art, or from a written plan, which a ruin may hold. " +
			"Every song costs rest, and a little of what fits it: water for a song that makes things grow, warmth for one that makes light, and food for the heavy work of weapons and armour. It strains the land as a spell of that price does. A village that keeps no iron arms itself this way. " +
			"An oaksinger laying a [b]forest path[/b] through the woods sings the trees aside instead of felling them: no axe, no wood, nothing felled for a covenant to count, twice the work, and forest floor under the path after. Each tile sung aside costs rest and strains the land a little: a long sung road is a day or two's hard singing. " +
			"[b]The woods come faster where songs are sung[/b]: sing often and they creep over open ground and in between the huts, though never onto a building, a field, a pen, or a path. Stop, and in a year or two they are as slow as before.") % Words.and_list(Array(works))



## 0.98 (oak_lantern): the lantern-staff and the waking song, from the data (after Oaksinging's page).
static func _oak_lantern_words(defs) -> String:
	if not defs.has("processes", "sing_lantern_staff") or not defs.has("processes", "wake_lantern"):
		return ""
	var wk: Dictionary = defs.get_def("processes", "wake_lantern")
	return ("\n\nAn oaksinger can sing a [b]lantern-staff[/b] out of a living tree's limb (Do → Cast, beside a standing tree, spring to autumn), and [b]the tree is left standing[/b]: nothing felled, no sapling to tend. " +
			"Set the staff in the ground between two stones (Build: a sung glow-lantern) and it is a glow-lantern like a caster's, never fed. " +
			"Any glow-lantern, whether sung or cast, is woken by the [b]waking song[/b] (stand beside it, Sing it awake, any season): it shines for about %d nights, as with a Glimmer cast into it.") % Fire.as_nights(float(wk.get("wakes_lantern", {}).get("hours", 0)))


## 1.1 (thornwall, sim/systems/oaksong.gd): standing trees sung into a wall, and gates in it.
static func _thornwall_words(defs) -> String:
	if not defs.has("processes", "sing_thornwall") or not defs.has("structures", "thornwall"):
		return ""
	return ("\n\n[b]Thornwall[/b]. An oaksinger can sing a standing tree or a bush into a living wall: its limbs knot together and grow thick with thorns, and nobody walks through it. It keeps raiders and beasts out and gives cover in a fight, as a palisade does, and no axe or poles go into it. " +
			"Only a tree or a bush that already grows there can be sung this way, never open ground, a stump, or a young tree, so a thornwall runs where the woods and thickets are. " +
			"From spring to autumn, stand under a tree or in a bush and sing it, one at a time, or [b]sing a thornwall as you walk[/b] the line you want: every standing tree or bush you step onto becomes thornwall, each step waiting on the song. Moving another way stops it. " +
			"Sing a [b]thorn gate[/b] into a thornwall beside you, or into the tree or bush you stand in, to let your own people through: raiders, beasts, and the restless dead find it barred. " +
			"Each costs rest and a little water.")


## 0.82: spells grow with use, and each has its cooldown in a fight (data/spells, config spellcraft).
static func _spellcraft_words(defs) -> String:
	var eg := PackedStringArray()
	for m in defs.get_def("spells", "firebolt").get("modifiers", []):
		eg.append("%s (%s)" % [String(m.label), String(m.words)])
	return ("\n[b]Spells grow with use[/b]: every cast teaches you that spell a little more, though nothing shows how much. Now and then a spell grows a new way of working, one of its own few, and which one comes is not yours to choose: the first after a handful of casts, each after that slower to come. Firebolt's are %s. " +
		"What a spell has grown shows on its row and its card. Each makes the spell a little dearer to cast.\n\n" +
		"[b]Cooldowns[/b]: in a fight each spell needs some rounds to gather again before it can be cast once more. While every bolt you could throw is gathering, the Magic method holds back, or fights with what is in hand. The Stance sheet and the spell's row say how many rounds are left. Out of a fight, a spell's price is what paces it.") % Words.and_list(eg)


## 0.86 (sim/systems/hollow.gd): what the hollow art leaves on the land and on people, from the data.
static func _hollow_words(defs) -> String:
	var c: Dictionary = defs.config.get("hollow", {})
	if c.is_empty():
		return ""
	var ash := ""
	for cid in defs.ids("crops"):
		if float(defs.get_def("crops", cid).get("hollow", 0.0)) > 0.0:
			ash = String(defs.get_def("crops", cid).get("label", cid))
			break
	return ("\n\n[b]The land goes grey[/b]. Hollow magic leaves something on the land where it is worked that no rite lifts: each cast a little, and raising a thrall a great deal. It fades only over years. " +
		"The greyer the land, the more blight takes its crops, the thinner its harvests and gatherings, the further the game keeps off, and the dimmer its lights and colours. " +
		"Those who live in it grey too, skin and hair, and need less: food, water, and warmth run down slower. " +
		"\n\n[b]Coming round[/b]. Not everyone minds. Living in the grey, friends who have come round to it, word of the old ways from someone trusted, and the hollow art doing them good all bring people round; the curious and the ambitious come round quicker; the caring and the timid come slower; and a god's favour holds them back. " +
		"Those who have come round think less ill of a hollow cast they see. Sooner or later they let their god go (every god forbids it), and say the land is only resting. Those who haven't say it is sick, and in time move away. " +
		"\n\n[b]A hollow village[/b]. Where the willing live together, a hollow cast drawn from one of them is spread over the household, a little rest each, and nobody counts it a crime. Thralls weed their master's fields. " +
		("A dead crop cleared from grey ground leaves %s seed in the earth: it takes only in grey ground, shrugs off its blight, and is poor food, but food. " % ash.to_lower() if ash != "" else "") +
		"A head come round to it may keep the old ways as the village's covenant, and the rest come round faster for it.")


static func _land_balance(defs) -> String:
	var c: Dictionary = defs.config.get("balance", {})
	if c.is_empty():
		return ""
	var shrine := String(defs.get_def("structures", String(c.shrine)).get("label", "standing stones")).to_lower()
	return ("\n[b]The land keeps the balance[/b]. Every spell also draws on the land it is cast in: a village's ground and the land about it (out in the wilds it strains nobody's). The dearer the spell, the more it draws. " +
		"The land heals on its own in time. One caster now and then never notices; a place that leans on magic every day wears its land thin, and it shows by degrees:\n" +
		"· spells cast there cost more and go awry more often: paid for, nothing done;\n" +
		"· worse, the land draws on whoever stands near the caster (they feel suddenly drained, and may come to suspect you);\n" +
		"· crops grow slower and sour in the ground, and kept animals sicken and die;\n" +
		"· at the worst the dead don't rest: at night they rise from their graves, as strong and as skilled as they were, and go for whoever they hated most. Someone who loved you only stands at your door the first time. Leave the land sour, and on another night they come in.\n" +
		"· the game a village has overhunted rises with them, and goes for the hunters: rabbits first, then deer, and boars on the worst land. Hunt less than the land breeds and there is nothing to rise.\n" +
		"[b]On such a night[/b] a shut door or gate holds them for some hours, stone the longest. By morning they are gone, but one you bring down never walks again. " +
		"[b]What can be done[/b]: cast less, or somewhere else; let the land rest; [b]Tend the land[/b]; raise [b]%s[/b] (Build), which heal the land about them twice as fast and make a tending beside them count double. " % shrine +
		_tend_words(defs) +
		"Someone who knows some magic reads the land before it shows (Do → Cast, the chore board, and a long press on the map say how it is). Anyone hears it as news.")


## 0.58: Tend the land, the spell everyone who knows magic knows, from the data.
static func _tend_words(defs) -> String:
	var Magic = load("res://sim/systems/magic.gd")
	var Strain = load("res://sim/systems/strain.gd")
	if not defs.has("spells", Strain.TEND):
		return ""
	var sd: Dictionary = defs.get_def("spells", Strain.TEND)
	return ("[b]Tend the land[/b] is a spell, and anyone who knows magic knows it: nothing to learn, nothing lasting to pay, nobody to ask. Do → Cast, anywhere in a village's land that bears strain: you stand still %d minutes working it, and at the end it eases the land (more the better your magic, and twice beside standing stones), once a day for each village's land. Walk off, sleep, or fight before the end and it's lost. Its price comes at the end, a little of everything: %s. It is the one spell that puts no strain on the land and never goes awry. [b]Dug-out ground[/b] close by makes other spells, and Oaksinging, fail: the more of it there is within %d tiles and the closer, the more often, up to half of them, and it is twenty years and more before the ground heals. Without magic you can't tend the land at all: a household with nobody who knows magic has only rest and standing stones. " % [
			int(sd.effect.minutes), Magic.cost_words(defs, Strain.TEND), load("res://sim/systems/spoil.gd").SCAR_REACH])


## 0.68 (sim/systems/sward.gd): hay grown in a pen, from the data.
static func _sward_words(defs) -> String:
	var c: Dictionary = Sward.cfg(defs)
	if c.is_empty():
		return ""
	return ("[b]Hay of your own[/b]: gather %s on any meadow in %s (Do), then stand beside a pen and Do → %s, in %s: a tile of its open ground sown a round. After about %d growing days (winter's don't count) it is a %s, and hay is cut there as on any meadow (summer and autumn). In %s it creeps out to the pen's open ground beside it, but never past the hurdles: pens side by side are one pen, and nothing outside a pen ever takes. The herd grazes it without eating it bare.\n\n" % [
			String(defs.get_def("items", String(c.seed)).label).to_lower(), Words.or_list(PackedStringArray(defs.get_def("processes", String(c.take)).get("requires", {}).get("season", []))) if String(c.take) != "" else "summer",
			String(defs.get_def("processes", String(c.pid)).label), Words.or_list(PackedStringArray(c.sow_seasons)), int(c.days),
			String(defs.get_def("terrain", String(c.into)).label).to_lower(), Words.and_list(PackedStringArray(c.seasons))])


## 0.57 (systems/pens.gd): room in a pen, a pen for each kind, from the data.
static func _pen_words(defs) -> String:
	var Pens = load("res://sim/systems/pens.gd")
	return ("[b]Pasture[/b]: a pen on plain grass gives %d pasture, %s. %s Pens side by side are one pen, so their pasture adds up: build a new pen against an old one to make it bigger. The mark in the middle of a pen shows the pasture used and given, red when it's over.\n\n" % [Pens.pen_room(defs, {"type": "pen"}), Pens.rich_words(defs), Pens.takes_words(defs)] +
		"[b]Over its pasture[/b]: the animals share the grass and eat hay and grain from the stores for the rest, even in summer. A kind has young, hatches chicks, or takes in a stray only while its own pen has pasture to spare. Tap a pen to see what's in it.\n\n" +
		"[b]A pen for each kind[/b]: a household keeps each kind to a pen of its own where it can (another kind's empty pen is no help: build onto its own). At your home the pens are yours to share out.\n\n" +
		"[b]Strays[/b]: an animal left loose out past the village, with nobody of its household near, may stray in the night. It wanders off and is nobody's: the land map marks where one of yours was going. Find it and tame it again. A pen keeps it.\n\n" +
		"[b]Cats and dogs roam[/b]: no pen holds them. A kept cat goes about the village as it likes, and a dog follows you. In a fight, your dog goes for whatever is fighting you if it's close by, but it won't chase game that runs.\n\n" +
		"[b]Cats[/b] eat only fish and meat. A cat kept at home takes a fish or a piece of meat from the stores itself when it's hungry, what keeps least first, so what keeps longest goes last; with none there it comes to you hungry, and a hungry cat may stray. A fed cat stays. Tap your cat or your dog to give it a name.\n\n" + _pets_words(defs))


## 0.88 (Needs.well_of): the needs that lift mood when well met, and thriving, from the data.
static func _well_words(defs) -> String:
	var bits := PackedStringArray()
	for id in defs.ids("needs"):
		var d: Dictionary = defs.get_def("needs", id)
		if d.has("well"):
			bits.append("%s %s" % [String(d.label).to_lower(), String(d.well.label).to_lower()])
	if bits.is_empty():
		return ""
	var p: Dictionary = defs.config.person
	return "[b]Needs well met[/b] lift it above content: %s. Everyday care keeps you content; these take a good home, friends, a name, and something to live for. From %d you are [b]thriving[/b] and learn a little faster.\n\n" % [
			Words.and_list(bits), int(p.get("thriving_mood", 75))]


## 0.72 (sim/systems/pets.gd): pets come to you when they're hungry, from the data.
static func _pets_words(defs) -> String:
	var Pets = load("res://sim/systems/pets.gd")
	var kinds := PackedStringArray()
	for id in defs.ids("animals"):
		if Pets.is_pet_kind(defs, id):
			kinds.append(String(Pets.spec(defs, id).get("noun", String(defs.get_def("animals", id).label).to_lower())) + "s")
	if kinds.is_empty():
		return ""
	return ("[b]Pets come to you when they're hungry[/b] (%s): one of yours that has gone hungry comes looking for you and goes round and round your feet while you're near, awake, and out of a fight, until it's fed (a cat only while you're at home). " % Words.and_list(kinds) +
		"Starving, it cries at you, and you can feed it there and then from your pack, or from the stores while you're at home; or tap it and Feed it. Left starving for %d days, a cat or a dog goes off to find its own food, a stray again: feed the dog, or tame the cat, to have it back.\n\n" % int(Pets.spec(defs, "cat").get("leaves_after_days", 3)) +
		"[b]A pet is company[/b]: a fed cat at home adds to everyone's belonging there, and a fed dog to its keeper's. A starving one gives nothing.\n\n")


## 0.57 (systems/wildlife.gd): rabbits and deer on the land, from the data.
static func _wild_words(defs) -> String:
	var w: Dictionary = defs.config.get("wildlife", {})
	if w.is_empty():
		return ""
	return "\n[b]Rabbits and deer[/b] live on the land in numbers: each stretch of land carries as many as its meadow and woods can, and they breed back toward that. Snare or hunt a stretch out and it gives no meat until they come back, slowly, and taking more than breeds back sours the land a little. Left alone they are at the crops, eating into a growing field's harvest (less inside a village, with people and dogs about), and they eat young trees and bushes to the ground. A rabbit or deer comes for a young planting at dawn or at dusk: walk near and it bolts, and the planting is spared; left to eat a couple of hours, it is gone. Fewer of them means more for you: berries, mushrooms, and roots give more where they've been hunted out. Hold the ground to see how much game is about."


## 0.88: the three jerkins, warm against tough, from the data: "".
static func _jerkins_words(defs) -> String:
	for id in ["quilted_jerkin", "leather_jerkin", "studded_jerkin"]:
		if not defs.has("items", id):
			return ""
	return "[b]Jerkins[/b]: a quilted jerkin is the warm one. A leather jerkin is tough instead, and iron riveted over one at the forge makes a studded jerkin, heavier: the most armour on the body.\n\n"


## An item's insulation, as a whole number (Clothes and gear reads its figures from the data).
static func _ins(defs, id: String) -> int:
	return int(defs.get_def("items", id).get("properties", {}).get("insulation", 0)) if defs.has("items", id) else 0


## 0.57: the better clothes of wool and linen, from the data.
static func _finery_words(defs) -> String:   # 1.5 (fine_clothes_social)
	if not defs.has("items", "lined_cloak"):
		return ""
	return "[b]Finery[/b]: good wool and leather, a lining, a dye, and a good or fine make all make clothes finer. The finer you're dressed, the sooner people agree to what you ask, the less they want in a trade, and the faster they warm to you in talk. It holds only while you wear it, it works the same for villagers, and it does nothing for armour. Your Character sheet says how finely you're dressed.\n\n"


static func _clothes057_words(defs) -> String:
	var rows := PackedStringArray()
	for id in ["wool_tunic", "quilted_jerkin", "wool_cape", "lined_cloak", "felt_boots", "wool_mittens", "hide_boots", "hide_gloves", "leather_boots", "leather_gloves"]:
		if not defs.has("items", id):
			continue
		rows.append(String(defs.get_def("items", id).label).to_lower())
	if rows.is_empty():
		return ""
	return ("[b]Better clothes[/b], sewn anywhere: %s. Boots, gloves, and mittens are worn on the feet and hands, slots of their own, so they add to what you wear on the body and over the shoulders. Hide is the warmest and the heaviest. Leather keeps the wet out, and leather boots turn a point of a blow.\n\n" % Words.and_list(rows) +
		"Villagers make the better clothes for their own when they can, the warmest first, for whoever is coldest; they make nothing for you, as you choose what you wear.\n\n")


## 0.50 (systems/vermin.gd): what keeps a store, in the data's own numbers.
static func _vermin_words(defs) -> String:
	var v: Dictionary = defs.config.vermin
	var has_cat: bool = defs.has("animals", "cat") and not defs.get_def("animals", "cat").get("livestock", {}).is_empty()
	return ("\n\n[b]Mice and damp[/b]: food kept beyond need draws mice. A home keeping more than about %d days of food a head draws them, the more the more it keeps, and they build up over weeks: a store kept full all year fills with them, and one eaten down each spring clears. They and the damp eat into its food, less in a better store, more in autumn and winter. A store's sheet says how bad it is. " % roundi(float(v.free_days)) +
		("[b]A cat[/b] kept at home keeps the mice down in every store there. A stray comes now and then to a home whose stores are thick with mice, and goes again if nobody takes it in (Do → Take in a cat beside it; a fish or meat in the pack helps). " if has_cat else "") +
		"So keeping more than you need costs something: eat down what's old, build a granary or stone stores, and keep a cat.")


## 0.64: the deeper spells, from the data: each one's magic, price and what it does.
## Knowing how (sim/systems/knowledge.gd): skill is how well, knowing is whether.
static func _knowing_words(defs) -> String:
	var K = load("res://sim/systems/knowledge.gd")
	return ("[b]Knowing how[/b]: a skill is how well you work; knowing is whether you can make a thing at all. Everyone knows the basics: stone tools, a club, a sling, a spear, torches, a reed cape and a hide cloak, stitching pelts into a hide, a fur hood and a pelt cloak, cooking, drying, smoking, and salting food; and the plain buildings (a campfire, a lean-to, a hut, a field, a pen, a drying rack, a nest, a palisade, paths). " +
		"Being taught a skill brings its first craft with it: a berry cordial with medicine, smelting iron with smithing. Everything else is learned, however skilled you are: a longbow, a quilted jerkin, a pike, the forge's other work, weaving, the other remedies, stone buildings, and bridges. Learn it from someone who knows it (Talk → Ask how to make, a lesson of %d hours, free between friends), from a written plan, or by taking one apart: a better chance the more skill you have at the craft, and each try on the same kind a little likelier. A building can also be worked out by studying one that stands. " % int(K.LESSON_HOURS / load("res://sim/systems/requests.gd").LESSON_PACE) +
		"Craft folds what you don't know how to make under [b]Don't know how yet[/b], each saying how it is learned; a building you don't know isn't on the Build tab at all until you learn it. A household that wants a thing nobody of it can make will pay more for one.")


static func _weaving_words(defs) -> String:
	var Magic = load("res://sim/systems/magic.gd")
	var rows := PackedStringArray()
	for id in defs.ids("spells"):
		var d: Dictionary = defs.get_def("spells", id)
		if not String(d.get("effect", {}).get("type", "")) in ["unweave", "dispel", "lay_to_rest", "aura"]:
			continue
		var lvl := int(d.get("min_magic", 0))
		rows.append("[b]%s[/b]%s: %s" % [d.label, (" (magic %d)" % lvl) if lvl > 0 else "", Magic.effect_words(defs, id)])
	if rows.is_empty():
		return ""
	return "\n[b]The deeper spells[/b]: some are taught only to a mage further on: the hermit teaches them once your magic reaches the level each asks, and a scroll of one can't be read before then. Lay to rest nobody living teaches: it is found written in the old ruins.\n[b]Spell scrolls[/b]: found in ruins, or written by someone who knows the spell, with paper and ink (Do → Write a plan): very hard, nearly every sheet spoiled until both calligraphy and magic reach %d, then easier with skill. Read one (Do → Cast, under Scrolls) and the spell is yours at its price; the scroll is used up.\n" % int(Calligraphy.SCROLL_AT) + "\n".join(rows) + \
		"\n[b]Auras[/b] are held, not cast and done: the Cast tab says what you hold and lets it go, and so does the status line while you hold it."


## 0.64: what the deeper spells mean in a fight, for the Fighting page.
static func _fight_magic_words(defs) -> String:
	if not defs.has("spells", "unweave"):
		return ""
	return "\n\n[b]Spells against spells[/b]: someone who knows Unweave and fights standing Protect or with the Magic method may pull apart a spell cast against them or theirs as it forms: a bolt, a ward, anything. It is paid for all the same and nothing comes of it; the better their magic than the caster's, the likelier. Your own stance does it for you (turn it off on the Stance sheet). An aura changes a fight about whoever holds it: a Bulwark is armour to their side (spells still go through), a Steadfast their nerve, a Dread the other side's loss of it, and a beast won't close through Dread unless it is at bay. Dispel ends a ward or an aura on someone beside you."


static func _magic_tree(defs) -> String:
	var Magic = load("res://sim/systems/magic.gd")
	var builds := PackedStringArray()
	var bolts := PackedStringArray()
	for id in defs.ids("spells"):
		var d: Dictionary = defs.get_def("spells", id)
		if not d.get("requires_spells", []).is_empty():
			builds.append("%s on %s" % [String(d.label).to_lower(), Magic.spell_labels(defs, d.requires_spells)])
		if String(d.get("kind", "")) == "combat":
			bolts.append("%s %s, %s (%s)" % [String(d.label).to_lower(), String(d.effect.damage), ("arm's length" if int(d.range) <= 1 else "%d tiles" % int(d.range)), Magic.cost_words(defs, id)])
	return ("\n[b]The tree[/b]: some spells build on others, and nobody can be taught one, work it out or read it until they know what it builds on: %s. " % "; ".join(builds) +
		"How each is had: those who know the gentler arts (quicken and calm among them; the hermit, at the start) teach them; the fighting ones are worked out alone, or read where old hands wrote them: far sight at the fallen watchtower, the healer's arts at the healer's hut, and thunderbolt and stone fist in the cave. Writing beyond you says what it builds on.\n\n" +
		"[b]Bolts[/b] are each paid in their own needs: %s. In a fight the Magic method throws the hardest bolt you can pay for, then the next when that need runs low, so knowing bolts of different prices keeps a mage fighting longer; your stance stops well short of collapsing or freezing (a card of your own stops where you set it). Tap a bolt on the Cast tab to throw it first while you can. Frost shard slows what it strikes.\n\n" % "; ".join(bolts) +
		"[b]Quicken[/b] hurries the crop in a field beside you three days on, once a crop. [b]Calm[/b] turns away the beasts near you that mean harm (each may hold its nerve), soothes a kept or straying animal so it tames more easily, and eases anyone near you in a bad spell; Subdue with the Magic method calms before it strikes. [b]Far sight[/b] fills in your household's map for a long way about you." +
		"\n\n[b]Staves and idols[/b]: one imbued for a spell you know (Cast tab, at twice that spell's price) makes it cheaper while held, and may crack with each cast; how they're made and held is under Fighting." + _enchantments(defs))


## The Magic page's Enchantments, from the data (systems/enchant.gd).
static func _enchantments(defs) -> String:
	var Enchant = load("res://sim/systems/enchant.gd")
	var Magic = load("res://sim/systems/magic.gd")
	var ids: Array = Enchant.ids(defs)
	if ids.is_empty():
		return ""
	var hermit: Array = defs.config.get("mapgen", {}).get("hermitage", {}).get("spells", [])
	var lines := PackedStringArray()
	var days := 0
	for id in ids:
		var d: Dictionary = defs.get_def("spells", id)
		days = maxi(days, roundi(float(d.effect.get("days", 0))))
		var how := ("the hermit teaches it" if id in hermit else "nobody teaches it at first: %s" % Magic.sources_words(defs, id).replace("taught by someone who knows it, ", "").replace("taught by someone who knows it or ", "").replace("taught by someone who knows it", "taught by whoever has learned it"))
		var on: String = Words.and_list(PackedStringArray(d.get("requires_spells", []).map(func(r): return String(defs.get_def("spells", String(r)).label).to_lower())))
		lines.append("[b]%s[/b]: %s; %s, at %s%s; %s." % [String(d.label), Enchant.gives_words(defs, id), Enchant.ON_WORDS.get(String(d.effect.get("on", "")), "a thing"),
				Magic.cost_words(defs, id), (" (it builds on %s)" % on) if on != "" else "", how])
	return ("\n\n[b]Enchantments[/b]: a spell laid on one thing you carry (Cast tab, Enchant), an hour's working standing still. Its price is paid once at the end, in your own needs, and the land takes twice a cast's strain for a working that lasts. It holds about %d days and then fades (you're told); while it is fresh an enchanted thing is worth more in trade and as a gift. A thing takes one enchantment at a time.\n" % days) + "\n".join(lines)



static func _num(x: float) -> String:
	return ("%d" % int(x)) if x == floorf(x) else ("%.1f" % x)


## 0.43: the rest need's night (sleep cycles), read from the data: "" without one.
## 0.50.3: tired work is slower, from rest's stages (Needs.work_pace).
static func _tired_words(defs) -> String:
	if not defs.get_def("needs", "rest").get("stages", []).any(func(st): return st.get("effects", {}).has("work_pace")):
		return ""
	return "\n\n[b]Tired work is slower[/b]: the more tired you are, the slower work goes (Exhausted also saps strength, slower again). Walking isn't slowed by tiredness until you're exhausted. Skipping a night costs you most of the next day's work."


## 0.50.3: what cooking does for fish and meat, from the data.
static func _cooked_words(defs) -> String:
	var bits := PackedStringArray()
	for pair in [["raw_meat", "cooked_meat"], ["raw_fish", "cooked_fish"]]:
		if defs.has("items", pair[0]) and defs.has("items", pair[1]):
			var a: Dictionary = defs.get_def("items", pair[0])
			var b: Dictionary = defs.get_def("items", pair[1])
			var more := int(b.properties.get("nutrition", 0)) > int(a.properties.get("nutrition", 0))
			var longer := int(b.get("spoilage", {}).get("fresh_for_hours", 0)) > int(a.get("spoilage", {}).get("fresh_for_hours", 0))
			if more or longer:
				bits.append("%s %s" % [String(b.label).to_lower(), "feeds more and keeps longer" if more and longer else ("feeds more" if more else "keeps longer")])
	return ("Cooked is better than raw: " + "; ".join(bits) + ".") if not bits.is_empty() else ""


static func _night_words(defs) -> String:
	for id in defs.listed("needs"):
		var c: Dictionary = defs.get_def("needs", id).change
		if String(c.driver) != "awake" or not c.has("night"):
			continue
		return " Rest runs down faster at night and slower by day, so a night up tires you far more than a day's work."
	return ""


## 0.42 (piece A): the Fighting page's arms: every weapon in the data with its blow, reach,
## hands and traits, and the armour rules.
static func _arms_words(defs) -> String:
	var rows := PackedStringArray()
	for id in defs.listed("items"):
		var d: Dictionary = defs.get_def("items", id)
		if d.has("weapon") and not d.get("caster", {}).has("spell"):   # 0.58: a staff once, not every imbued one
			rows.append("[b]%s[/b]: %s." % [String(d.label), Arms.words(d.weapon)])
	var armour := PackedStringArray()
	for id in defs.listed("items"):
		var d: Dictionary = defs.get_def("items", id)
		if int(d.get("armour", 0)) > 0 or int(d.get("block", 0)) > 0:
			armour.append("%s %d" % [String(d.label).to_lower(), maxi(int(d.get("armour", 0)), int(d.get("block", 0)))])
	return ("\n\n[b]Arms[/b]: bare hands are d4. %s" % " ".join(rows) +
			"\n\n[b]Hands[/b]: a shield is held in the other hand, so it counts beside a one-handed weapon, a sling, a bolt, or an idol, never with a bow, a staff, or any two-handed weapon (the axe, pike, greatsword, and maul). What a two-handed weapon gives up in a shield it makes back in weight: each of its blows strikes one harder. With a bow out, the shield gives nothing; the sling goes with one. A [b]tower shield[/b] turns two points, but it is heavy on the arm and slows you; the front of a shield wall or a ring takes one up from the armoury when there is one. " +
			"[b]A shield blocks shots[/b]: while it is carried with a hand free for it, an arrow or a sling-stone that would land is now and then taken on it outright, before armour, more often on a tower shield (never a spell's bolt). Each shot blocked may crack it, and a cracked shield is gone. " +
			"[b]Parry and riposte[/b]: fighting with a weapon in hand (not bare fists, a bow, or a bolt), you may parry a blow from the foe you are facing, at most once a round: no damage. The better your melee than the striker's, the likelier, and likelier still fighting Defensive. A beast's bite is never parried, and beasts don't parry. Fighting Aggressive, or of a bold temper, a parry is followed by a riposte: a free blow back, if the striker is within reach. It all happens by itself. " +
			_hands_words(defs) +
			"[b]Armour[/b] adds up, one piece a place and the shield, to %d at most: %s. A ward is on top of it. Spells go straight through armour: against a bolt only a ward helps." % [Arms.ARMOUR_MAX, Words.and_list(armour)] +
			"\n\nWhich of your weapons is in hand follows your stance (see Stances); Pack & Storage's In hand row shows it." +
			"\n\n[b]A charge[/b]: in a fight, closing on a foe is a charge at a run; stepping back goes at your usual pace, so a charge catches whoever only gives ground, and someone running from the fight runs too, if not as hard. A beast that charges whoever hurt it (a boar) comes two or three tiles a round: shot from eight tiles, there is time for a shot or two before it is on you." +
			"\n\n[b]A palisade is cover[/b]: in a fight, someone on a stretch of palisade or just behind it is harder to shoot from outside it. Nobody strikes across it hand to hand: attackers from outside go round its end, by the gate. [b]Walls block walking[/b]: nobody walks through a palisade or a stone wall, you, villagers, beasts, and raiders alike; build a [b]wooden gate[/b] or a [b]stone gate[/b] (Build) on a wall's tile, or on open ground in its line, to let people through. Everyone passes a gate but hostiles (raiders, hostile beasts, the restless dead, and hostile bands), who find it barred: in a fight they climb the wall instead. Archers and casters whose side holds a palisade take their places on it or behind it." +
			_climb_words(defs) +
			"\n\n[b]Armour weighs on you[/b]: worn armour and a shield on the arm take a little off your pace, in a fight and on the road alike, the strong carrying it better and the weak worse; a shield slung while a bow or a two-handed weapon is out weighs nothing. The Pack and the Character sheet say what yours takes." +
			"\n\n[b]Shooting at close quarters[/b]: a sling or a bow is no use with a foe at arm's length. Then it's hand to hand with whatever else you carry (a knife or a club beside a sling is worth its weight), and back to shooting once they're off you." +
			_tool_jobs(defs))


## 0.58: how the stance leans the choice of weapon, and staves and idols, from the data.
static func _hands_words(defs) -> String:
	var out := "\n\n[b]The stance leans the choice[/b]: a weapon in both hands is worth more or less to each way of fighting, against the shield's block a free hand gives, so Aggressive takes up the greatsword, the pike, or the axe; Defensive the bow; Protect a spear or a sling with a shield; and Subdue the maul or the club. A Magic stance carrying a bow shoots a foe past the bolt's reach as it closes, and casts once the bolt can reach. "
	if defs.has("items", "staff") and defs.has("items", "idol"):
		out += "\n\n[b]Staves and idols[/b]: made only by someone who knows magic and has read a staff-maker's or an idol-carver's writing (found in ruins, the healer's hut, and the cave, or bought from a market town's trader; nobody teaches it, and reading it uses it up): a staff at crafting 10 by a fire, an idol at crafting 8. Imbue one on the Cast tab for a spell you know, paying twice that spell's price in its needs at once. Held, that spell costs less, more so with a staff than an idol, and with a better grade. A staff takes both hands, an idol one: in a fight a Magic stance holds the staff over a shield only if the saving is worth more to it. Each cast through one may crack it, a staff more often than an idol. A staff is also a quarterstaff (d6, two-handed)."
	return out


## 0.54.2: tools in tiers, the tool slot, and the iron chain's first step.
static func _tiers_words(defs) -> String:
	var stone := []
	var iron := []
	var steel := []
	for f in Tools.families(defs):
		for k in f.order:
			var pid := ""
			for p in defs.listed("processes"):
				var pd: Dictionary = defs.get_def("processes", p)
				if String(pd.get("kind", "")) == "craft" and pd.outputs.any(func(o): return String(o.item) == String(k)):
					pid = p
					break
			if pid == "":
				continue
			var at_forge := String(defs.get_def("processes", pid).get("requires", {}).get("station", "")) == "forge"
			if at_forge and float(defs.get_def("processes", pid).get("requires", {}).get("skill_level", 0.0)) >= 20.0:
				steel.append(String(defs.get_def("items", k).label).to_lower())   # 1.2: a master smith's
			elif at_forge:
				iron.append(String(defs.get_def("items", k).label).to_lower())
			else:
				stone.append(String(defs.get_def("items", k).label).to_lower())
	return ((" [b]Stone and iron[/b]: stone tools (%s) are a shaped stone lashed to a pole, made anywhere (Craft); iron ones (%s) are forged, by someone taught smithing. A fishing rod wants a line as well: reed rope for a stone one, linen thread for an iron one. " % [Words.and_list(PackedStringArray(stone)), Words.and_list(PackedStringArray(iron))]) +
			"There's no mining ore without a pickaxe, so the iron chain starts with a stone one: quarry stone by hand, make a stone pickaxe, mine the ore, make charcoal, smelt iron at a forge, then forge the iron tools. " +
			(("[b]Steel[/b]: a smith of thirty or more works iron and charcoal into steel at the forge, and forges it into the best tools there are (%s), and a steel axe and knife: quicker than iron, harder in a fight, and they last far longer. Smithing villages make them, and trade them. " % Words.and_list(PackedStringArray(steel))) if not steel.is_empty() else "") +
			"[b]One tool is held at a time[/b] (Pack & Storage's Equipped fold): starting work takes up the best tool you carry for it, and a round goes at that tool's pace. Equip another, or Unequip it, in the Pack. " +
			"A household shares its tools: one left in a store at home is taken up by whoever's work it helps. " +
			"[b]Tools wear out[/b]: work, and the blows a weapon lands, wear them down until they break: stone soonest, iron later, and steel last. Long-press one for how worn it is and how many uses it has left. A household without its tool works slower until a smith makes it another.")


## 0.52: how fighting skills grow, and the training buildings, from the data (systems/training.gd).
static func _training_words(defs) -> String:
	var out := "\n\n[b]Getting better at it[/b]: melee, ranged, and magic grow only by use. A real fight teaches fast, and costs blood; a lesson from someone better counts for more than practice alone, and more again with your hands on the work."
	var rows := PackedStringArray()
	for t in Training.drill_types(defs):
		var d: Dictionary = defs.get_def("structures", t)
		var found := PackedStringArray()
		for sid in defs.listed("structures"):
			for f in defs.get_def("structures", sid).get("finds", []):
				if t in f.get("plans", []) and not ("the " + String(defs.get_def("structures", sid).label).to_lower()) in found:
					found.append("the " + String(defs.get_def("structures", sid).label).to_lower())
		rows.append("[b]%s[/b], built at construction %d once you know its plan: %s." % [String(d.label), int(d.build.get("min_level", 0)), Training.purpose(defs, t)]
				+ ((" Its plan is found at %s, sold written by some far traders, taught by someone who knows it, or worked out beside one that stands." % Words.or_list(found)) if not found.is_empty() else ""))
	if rows.is_empty():
		return out
	return out + "\n\n[b]Training[/b]: the safe road between, at a craft's pace: " + " ".join(rows) + \
			" Drilling never hurts you, but it is hard work, and it stops once you are too worn to keep at it." + \
			_muster_words(defs)


## 0.53: what a yard or the butts does for a village's defence, from the data.
static func _muster_words(defs) -> String:
	var bits := PackedStringArray()
	for t in Training.drill_types(defs):
		var m := float(defs.get_def("structures", t).get("effects", {}).get("muster", 0.0))
		if m <= 0.0:
			continue
		var sk := PackedStringArray()
		for s in defs.get_def("structures", t).get("serves", []):
			sk.append({"melee": "hand to hand", "ranged": "with a bow or a sling"}.get(String(s), String(s)))
		bits.append("with %s at home everyone of it who fights %s counts for more" % [String(defs.get_def("structures", t).label).to_lower(), Words.or_list(sk)])
	if bits.is_empty():
		return ""
	return " [b]A drilled village defends better[/b]: when a band comes against it at night, " + "; ".join(bits) + ", whatever their skill: they have learned to stand together. Two yards are no better than one, and a yard does nothing for a village of archers."


## 0.43: what gear is for at work, from the data: a process that needs a tool carried (the
## axe's Fell timber) or goes better with one (`aided_by`: the knife), and a knife's dressing.
## 0.54.2: tools in tiers (`requires.tool_any`, `tools`): a needed one's pace, a speed-up's.
static func _tool_jobs(defs) -> String:
	var by := {}
	for pid in defs.listed("processes"):
		var d: Dictionary = defs.get_def("processes", pid)
		var need: Dictionary = Tools.needed(defs, d)
		for t in need:
			var poor := float(d.get("tool_yield", {}).get(t, 1.0)) < 1.0   # 1.3: the handaxe fells badly
			by[t] = by.get(t, []) + ["%s needs one%s" % [String(d.label), (", and goes slowly with it and brings less" if poor else ", and goes slowly with it") if float(need[t]) > 1.0 else ""]]
		for t in d.get("tools", {}):
			if not need.has(t):
				by[t] = by.get(t, []) + ["%s goes quicker with it" % String(d.label)]
		var a: Dictionary = d.get("aided_by", {})
		if not a.is_empty():
			var how := []
			if a.has("labour_mult"):
				how.append("goes quicker")
			if a.has("yield_mult"):
				how.append("brings more")
			by[String(a.item)] = by.get(String(a.item), []) + ["%s %s with it" % [String(d.label), Words.and_list(how)]]
	for id in defs.listed("items"):
		var dr := float(defs.get_def("items", id).get("dressing", 0.0))
		if dr > 0.0:
			by[String(id)] = by.get(String(id), []) + ["a kill or a slaughter gives more meat and hide"]
		if defs.get_def("items", id).has("builds"):   # 0.85: the hammers
			by[String(id)] = by.get(String(id), []) + ["raising or mending a building goes quicker with it"]
	if by.is_empty():
		return ""
	var rows := PackedStringArray()
	for item in by:
		rows.append("[b]%s[/b]: %s." % [String(defs.get_def("items", item).label), "; ".join(by[item])])
	return "\n\n[b]Tools as well as weapons[/b]: " + " ".join(rows) + _tiers_words(defs) + " Cutting poles and chopping firewood are by hand: with an axe, Fell timber brings both at once. Where a tree is felled the wood grows back in a season, unless you [b]Grub out stumps[/b] there: then it is open grass for good, quicker underfoot and room to build, with less about it to forage and hunt; the roots burn."


## 0.70 (sim/systems/cattle.gd): cows and pigs, from the data.
static func _cattle_words(defs) -> String:
	if not defs.has("animals", "cow") or not defs.has("animals", "pig"):
		return ""
	var cow: Dictionary = defs.get_def("animals", "cow")
	var pig: Dictionary = defs.get_def("animals", "pig")
	var cl: Dictionary = cow.livestock
	var pl: Dictionary = pig.livestock
	return ("[b]Cows[/b]: big, dear, and hungry. A fed cow gives %d milk a day (Do → Milk the cows); out of the grazing it eats three times the hay a goat does, and it takes as much pasture as %d goats. A calf comes now and then in spring. Slaughtered, a cow gives plenty of meat and %s. A [b]hide[/b] keeps, and tans into leather on a drying rack (Craft → Tan a hide). [b]Leather[/b] makes a purse or a leather jerkin. Milk keeps only a day: churn it into [b]butter[/b], which keeps three weeks, or press it into a [b]cheese[/b] on a drying rack, which keeps four months: a summer's milk for the winter. Some villages keep a few cows, and feral herds keep to the meadows at the woods' edge.\n\n" % [
			int(cl.product.qty), int(cl.room) / maxi(1, int(defs.get_def("animals", "goat").livestock.room)), _hides_of(defs, cow)] +
		"[b]Pigs[/b] eat what people leave. Kept within %d tiles of woods, a pig forages for itself from spring to autumn; away from the woods, and all winter, it eats from the stores at home (%s), and whatever goes off in the stores at home it eats by itself, so nothing rots to waste. Pigs breed fast, from spring to autumn. Some villages keep pigs, and feral pigs root in the far woods; brought to bay, a pig turns on whoever attacks it, like a boar.\n\n" % [
			int(pl.forages.within), Livestock.food_words(defs, "pig")])


static func _hides_of(defs, animal: Dictionary) -> String:
	for d in animal.get("drops", []):
		if String(d.item) == "hide":
			return defs.count_words("hide", int(d.qty))
	return "no hide"


## 0.54 (sim/systems/textiles.gd): sheep and shearing, from the data.
static func _sheep_words(defs) -> String:
	if not defs.has("animals", "sheep"):
		return ""
	var lv: Dictionary = defs.get_def("animals", "sheep").get("livestock", {})
	var shear: Dictionary = defs.get_def("processes", "shear_sheep") if defs.has("processes", "shear_sheep") else {}
	var seasons: Array = shear.get("requires", {}).get("season", ["summer"])
	return ("[b]Sheep[/b] are kept like goats, with lambs in %s, but they give no milk: their fleece is shorn once a year, in %s (Do → Shear the sheep, standing beside the flock or its pen), and it grows back by the next. Some villages keep a small flock, and feral flocks keep to the high meadows by the rock. Wool is spun into yarn (see Clothes and gear).\n\n" % [
			Words.or_list(lv.get("breeds", {}).get("seasons", ["spring"])), Words.or_list(seasons)])


## 0.54: spinning, weaving and sewing, from the data.
static func _textile_words(defs) -> String:
	if not defs.has("processes", "spin_wool"):
		return ""
	var lvl := func(pid: String) -> int: return int(defs.get_def("processes", pid).get("requires", {}).get("skill_level", 0)) if defs.has("processes", pid) else 0
	var ins := func(pid: String) -> String:
		var bits := PackedStringArray()
		for i in defs.get_def("processes", pid).inputs:
			bits.append(defs.count_words(String(i.item), int(i.qty)))
		return Words.and_list(bits)
	return ("[b]Spinning, weaving, sewing[/b]: a [b]drop spindle[/b] is whittled from %s by anyone at crafting %d. Carried, it spins wool into yarn, or flax into linen thread, anywhere. At a [b]loom[/b] (a building whose plan you must learn: weaving villages know it and have one to study, and traders sell it written), yarn is woven into wool cloth, and thread into linen, from crafting %d. Sew cloth into peasant clothes from crafting %d, or into a wool cloak from crafting %d, anywhere, with no tool. Wool comes of shearing sheep in summer, and flax of a field (see Livestock, and Farming).\n\n" % [
			ins.call("make_spindle"), lvl.call("make_spindle"), lvl.call("weave_linen"), lvl.call("sew_peasant_clothes"), lvl.call("sew_wool_cloak")]) + _dye_words(defs)


## 1.3 (sim/systems/dyes.gd): dyes and wall hangings, for the clothes topic.
static func _dye_words(defs) -> String:
	if not defs.has("structures", "dye_vat"):
		return ""
	return "[b]Dyes[/b]: woad dyes blue, madder red, and weld yellow. Woad and weld grow wild in the meadows and madder at the edges of the woods, each in its own seasons, when a few show on the ground where they can be gathered, and now and then a round of gathering brings a seed; sown in a field, each comes up in a crop of its own. Sew first, then dye: any finished garment of wool or linen, from a smock to felt boots, steeped in a [b]dye vat[/b] with water comes out coloured. The vat is a plan to learn, and so is each colour: weaving villages know them. Knowing blue, you can dye all of them blue. Dyed things are worth more, and dyed clothes are worn as gladly as plain ones: your colours show, and people think a little better of someone well turned out.\n\n" + \
		"[b]Wall hangings[/b]: woven at a loom from yarn and one each of the three dyes, a hanging on the wall of a home makes it more comfortable for whoever sleeps there. One hangs on each home's wall, and stays up. They sell well, and weaving villages weave them to sell.\n\n"


## 0.53 (systems/paths.gd): the Building topic's paths, from the data.
## "grass or meadow"
static func _or_words(defs, terrains: Array) -> String:
	var words := PackedStringArray()
	for t in terrains:
		words.append(String(defs.get_def("terrain", String(t)).get("label", t)).to_lower())
	return Words.or_list(words)


## 0.54 (sim/systems/saplings.gd): taking and planting, from the data (the Gathering topic's and
## the Farming topic's paragraph).
static func _plantings_words(defs) -> String:
	var Saplings = load("res://sim/systems/saplings.gd")
	var c: Dictionary = Saplings.cfg(defs)
	var bits := PackedStringArray()
	for kind in ["woods", "berries"]:
		if not c.kinds.has(kind):
			continue
		var k: Dictionary = c.kinds[kind]
		var pd: Dictionary = defs.get_def("processes", String(k.take))
		var sd: Dictionary = defs.get_def("structures", String(k.type))
		var g: Dictionary = sd.grows
		var outs := PackedStringArray()
		for o in pd.outputs:
			outs.append(defs.count_words(String(o.item), int(o.qty)))
		var years := float(g.days) / float(Clock.year_days(defs.config.calendar))
		var take_seasons: Array = pd.get("requires", {}).get("season", [])   # 0.94: only in spring (the data's)
		bits.append("[b]%s[/b] (%s%s) gives %s; plant it as a [b]%s[/b] (Build) and in %s it is %s for good" % [pd.label,
				"in standing woods, not where trees were felled, poles cut, or wood chopped" if kind == "woods" else "at a berry thicket that hasn't been picked bare; the bush is bare after until the berries come again",
				(", only in %s" % Words.and_list(PackedStringArray(take_seasons))) if not take_seasons.is_empty() else "",
				Words.and_list(outs), String(sd.label).to_lower(),
				("about a year" if years <= 1.01 else "about %d years" % roundi(years)), String(defs.get_def("terrain", String(g.into)).get("label", "")).to_lower()]
				+ (", bearing from the summer after" if g.has("bears") else ""))
	if bits.is_empty():
		return ""
	var fruit := PackedStringArray()   # 1.5 (systems/orchard.gd)
	var kinds: Dictionary = load("res://sim/systems/orchard.gd").cfg(defs).kinds
	for kind in kinds:
		var k: Dictionary = kinds[kind]
		var pick: Dictionary = defs.get_def("processes", String(k.pick))
		fruit.append("%s in %s (%d days to grow)" % [String(kind), Words.or_list(PackedStringArray(pick.requires.season)), int(defs.get_def("structures", String(k.type)).grows.days)])
	var orchards := ""
	if not fruit.is_empty():
		orchards = ("\n\n[b]Fruit trees[/b]: %s. A few grow wild among the woods and stand out in blossom in spring: take a graft from one then, or two from a grown tree of your own, and plant it on grass or meadow. A wild one bears too, half as much, and is anybody's to pick. " +
				"A grown tree is picked every year. A frost while it is in blossom takes that tree's fruit for the year. Fruit you pick from another village's tree goes to their store, and they think better of you for it.") % Words.and_list(fruit)
	var any: Dictionary = defs.get_def("structures", String(c.types[0]))
	var tg: Dictionary = any.grows.get("tending", {})
	var tend_label := String(defs.get_def("processes", String(c.tend)).get("label", "Tend the young planting")) if String(c.tend) != "" else "Tend the young planting"
	return ("\n\n[b]Saplings and berry bushes[/b]: %s. Either wilts in about a week if it isn't planted, slower in the cold. Plant only on %s, and only in %s: winter ground is frozen, summer's too dry to take it, and an autumn planting couldn't root before the frost. " +
			"A young planting stands on its tile while it grows (hold it to see how long it has). In its first winter a hard frost may kill it, the colder the night the likelier. " +
			"[b]Tending[/b]: while it is young, a planting wants a hand every %d days, as a field does: stand beside it, Do → [b]%s[/b] (offered once it's due). Rain waters it for a few days, just as it does a field; in a summer drought it wants it every %d days, and nothing needs doing under winter's snow. Left untended past its time it grows at half pace and may wither and die. Tending another household's is a hand lent: they think the better of you for it.\n\n" +
			"[b]The woods creep[/b]: slowly, over years, the wild takes back what nobody tends. Grass and meadow among the trees turn to [b]forest floor[/b]; forest floor among the trees grows over into woods; and a young berry bush comes up by itself now and then beside a thicket. A field nobody has sown for three years goes back to meadow, and a village nobody lives in loses its brown earth to grass and its paths to the woods. Nothing grows over what stands or is planned, a path in use, the roads, or a living village's ground.") % [
			"; ".join(bits), _or_words(defs, any.build.get("on", [])), Words.and_list(PackedStringArray(any.build.get("seasons", []))),
			int(tg.get("every_days", 0)), tend_label, int(defs.config.climate.weather.get("drought_tend_days", 2))] + orchards


static func _paths_words(defs) -> String:
	var Paths = load("res://sim/systems/paths.gd")
	var c: Dictionary = Paths.cfg(defs)
	var kinds := PackedStringArray()
	for id in c.laid:
		var d: Dictionary = defs.get_def("paths", id)
		var need := PackedStringArray()
		for i in d.lay.inputs:
			need.append(defs.count_words(String(i.item), int(i.qty)))
		kinds.append("[b]%s[/b]: %s a tile; walking on it takes %d%% of open ground's time" % [d.label, Words.and_list(need) if not need.is_empty() else "no materials",
				roundi(float(d.move_cost) * 100.0)])
	var worn := ""
	if c.worn != "":
		var wd: Dictionary = defs.get_def("paths", c.worn)
		worn = " [b]%s[/b]s: grass and meadow where people walk often wear bare, quicker underfoot. Left alone a few weeks the grass takes them back. Only laid paths last for good. The way between two villages that trade often widens into a road, and raiders walk it too. Grass is slower to grow back near dug-out ground and a working smelter. [b]Stone wears smooth and grey[/b] where people walk most, and is as quick as ever." % wd.label
	return "\n[b]Paths[/b]: Build → Paths. %s. Lay one where you stand, or turn on [b]Lay a path as I walk[/b]: each tile you step onto that would take it is laid as you go (the step waits on the work; out of materials it stops and says so). Press the pad another way while a tile is being laid and laying as you walk stops there: that tile is left as it was and you step off the new way. Holding the pad, or pressing again the same way, keeps laying. A path never runs over trees, stumps, or berry bushes: the ground is cleared first. Laying does it for you, where you stand or as you walk: in the woods with an axe the tree is felled, the stump grubbed out (a bush is just grubbed out) and the path laid, one job, with the timber and roots into your pack; with no axe, or no room in the pack, it says why. Stop a tile part done (a card comes up, you open a sheet, you tap the toggle off, you go and do something else) and the work done stays with the tile (the felling and the grubbing too): anyone who lays a path there again, at any time, carries on where it was. [b]Plan a path as I walk[/b] marks each tile you step onto instead (drawn faint), with no waiting and nothing spent: your household lays the plans when it has the hands, before its own paths and nearest home first, felling and grubbing on the way if they carry an axe (a stone plan waits for stone in home's stores). Tap it again to stop; stand on a planned tile to take its plan off (Build → Take the plan off here). Laying as you walk and planning as you walk are one or the other. A better path can be laid over a lesser, not the other way; the map's roads and village earth are already as quick as an earth path. Paths are their own layer, not buildings: lay one under standing stones or a hut, or build anything on one, and taking either down leaves the other. Stand on a laid path to take it up (Build → Take up the path here: half its materials back, rounded up), or on a trodden one to let the grass back. Ground can be dug out on a trodden path, but a laid one has to be taken up first. [b]Forest paths[/b] are forest floor with a narrow trodden track down it, no materials, as quick as an earth path: woods villages lay them instead of earth, and anyone can lay one. Someone who knows Oaksinging lays a forest path straight through the trees: they are sung aside, not felled, so no axe is needed and no wood comes of it, for twice the work, some rest a tile, and a little strain on the land. [b]Good paths are worth having[/b]: paths laid about home are a little comfort to everyone living there (stone counts double), and they, and a road joining a village to a neighbour, add a little to its draw.%s" % ["; ".join(kinds), worn]


## 0.59: services offered to a village (sim/systems/services.gd), numbers from the data.
static func _services_words(defs) -> String:
	var c: Dictionary = defs.config.get("services", {})
	if c.is_empty():
		return ""
	return ("\n\n[b]Offering your services[/b]: at a village not your own, anyone grown of it hears Talk → Offer your services: as a healer (medicine %d or better, or a mending spell), hunter, builder, smith, or caster. " +
			"They say what they need now, read off them as they are, never made up: their sick and hurt that nobody of theirs can see to; game when their food runs low; a band or beasts near to drive off; hours on a plan of theirs with its materials in; arms for the unarmed; a tool their work lacks; their land tended, if they (or you) know it's strained. If nothing's needed, they say so. " +
			"Your word given, it waits: a healing or a tending within %d hours; game or labour within %d; a smith's work within %d. Hand over game and arms to anyone of theirs (their Talk sheet). " +
			"Kept, they think better of you, the more the more it mattered to them, and when they have food to spare they may press coin or food on you. Broken, they think less of you, and won't take your word again until they think better of you. " +
			"While you're at it, nobody asks you for help.") % [
			roundi(float(c.skill_least)), int(c.hours_healer), int(c.hours_hunter), int(c.hours_smith)]



## 0.92: the exploring band and the kit a band draws (sim/systems/explore_trip.gd, trip_kit.gd), from the code's numbers.
static func _explore_words(defs) -> String:
	return "[b]Explore[/b]: a band goes to a ruin, a cave, or an old site you have seen or heard of and searches it, as you would (a tab for each kind of place; the barrel is the searches left, and a ? is one you've only heard of, which may not be there): old coin, things finely made, plans, writing, and now and then something that wakes. They search until it is picked over or they have been at it long enough, and you see the land about it on your map after. Or it goes out a gate to the land beyond and comes back in days with what it found in that land's old places, and with word of the land: how many villages, and how many people. The world map shows a land scouted that way, and the first time you go there its villages are already on your map.\n\n" + \
			"[b]Kit for the trip[/b]: as a band sets out, each of them at home takes from home's stores what the trip wants: food for the days out on a trip of more than a few hours (never so much that home goes short), weapons and armour for a raid or a patrol (the last weapon stays home), the tool for the work on a hunt or a fishing trip, a bow or sling for a hunter with nothing to shoot with, and a light for an exploring band. Band status shows what each took. You are never given kit: while your band gathers (or once out, while you are still at home) the Band sheet offers [i]Take kit from home[/i], what the same rule would draw for you; one tap takes it, once a trip.\n\n"


## 0.92: the potion belt (sim/systems/belt.gd), from the data.
static func _belt_words(defs) -> String:
	var Belt = load("res://sim/systems/belt.gd")
	var bits := []
	for b in Belt.belts(defs):
		bits.append("a %s holds %d" % [String(defs.get_def("items", b).label).to_lower(), Belt.size_of(defs, b)])
	if bits.is_empty():
		return ""
	return ("\n\n[b]Potion belt[/b]: carry a belt and it is worn (the biggest you carry, unless you equip another), and the draughts you carry go on it, the best healing first, up to what it holds; if you know poisons, a vial of poison takes any place left. In a fight, when you are under half your health a draught from the belt is drunk at once and you still fight that round; from the pack, drinking takes the round. A vial on the belt is put on your weapon as the fight begins. The belt and what is on it are never put away, and show under Equipped, not again under Carried. %s. Sew one from a hide or from leather; villagers wear and use them too.") % _cap_first("; ".join(bits))


## The Pack page's coin pouches, from the data (systems/pouch.gd).
static func _pouch_words(defs) -> String:
	var Pouch = load("res://sim/systems/pouch.gd")
	var bits := PackedStringArray()
	for p in Pouch.pouches(defs):
		bits.append("a %s holds %d" % [String(defs.get_def("items", p).label).to_lower(), Pouch.size_of(defs, p)])
	if bits.is_empty():
		return ""
	return ("\n\n[b]Coin pouches[/b]: carry a pouch and it is worn on the belt (the biggest you carry, unless you equip another): your coin goes in it up to what it holds, the rest stays in the pack. The pouch and its coin show only under Equipped, in the pouch's place (the coin in it of what it holds: 43/60); Carried shows only the coin beyond that, and a second pouch you aren't wearing. " +
		"Coin in a pouch is never put away: Put away leaves it, and so does every villager's putting away. Paying, wages, and trades take from it first and the pack's coin fills it again. " +
		"With no pouch, coin is carried in the pack like anything else, and Put away stores it. %s. Sew a linen pouch or a hide purse; a smith forges an iron-bound purse; traders carry one, and some far places sell them.") % _cap_first("; ".join(bits))


static func _cap_first(t: String) -> String:
	return t.substr(0, 1).to_upper() + t.substr(1) if t != "" else t


## The ground: its heart, rotation, rest and paddies (Farming), from the data.
static func _soil_words(defs) -> String:
	var c: Dictionary = defs.config.get("soil", {})
	if c.is_empty():
		return ""
	var hungry := PackedStringArray()
	var easy := PackedStringArray()
	var paddy := PackedStringArray()
	for id in defs.listed("crops"):
		var d: Dictionary = defs.get_def("crops", id)
		if float(d.get("soil_hunger", 0.0)) >= 0.85:
			hungry.append(String(d.label).to_lower())
		elif float(d.get("soil_hunger", 1.0)) <= 0.25:
			easy.append(String(d.label).to_lower())
		if bool(d.get("paddy", false)):
			paddy.append(String(d.label).to_lower())
	var out := "\n[b]The ground[/b]: every field has its heart, shown as a %% when you sow or reap and when you tap the field. Each harvest takes some out, and the same crop again on the same ground takes more each time it runs. It comes back by itself, a little a day, faster while the field lies bare (winter rests it). A crop on tired ground gives less: %s minds it most, %s hardly at all, so it is the crop for poor ground. Rotate, and a field keeps most of its heart (a little less sown twice a year); grow one crop on it year on year and it wears down to little more than half. Rest and rotation are what bring it back." % [
			Words.and_list(hungry) if not hungry.is_empty() else "a hungry crop", Words.and_list(easy) if not easy.is_empty() else "a hardy one"]
	if not paddy.is_empty():
		out += " [b]Paddies[/b]: %s grows only in a field with water touching it (a stream, a mere, reeds, or a ford beside it): dig the field on the bank." % Words.and_list(paddy)
	return out


## How age tells in a fight (sim/systems/elders.gd, config combat.elders), for Fighting.
static func _elder_words(defs) -> String:
	var c: Dictionary = defs.config.combat.get("elders", {})
	if c.is_empty():
		return ""
	return "\n\n[b]Age[/b]: past old age, every year slows blows and shots a little more, and wears down the most HP a body can have. The old still fight, for their village or in a sally, and are worth that much less; the same for everyone, you too."


## Taking a plan apart (sim/systems/unmake.gd, the plan's `apart` in the data), for Plans and calligraphy.
static func _apart_plan_words(defs) -> String:
	var parts: Array = defs.get_def("items", "written_plan").get("apart", [])
	if parts.is_empty():
		return ""
	var back := PackedStringArray()
	var never := PackedStringArray()
	for p in parts:
		var label := String(defs.get_def("items", String(p.item)).get("label", p.item)).to_lower()
		if float(p.chance) > 0.0:
			back.append("the %s back %d%% of the time" % [label, roundi(float(p.chance) * 100.0)])
		else:
			never.append("the " + label)
	return "\n\n[b]Taking a plan apart[/b] (Do → Craft → Take apart): %s%s; the plan is gone either way. A scroll comes apart the same." % [
			Words.and_list(back) if not back.is_empty() else "nothing back", ("; %s never" % Words.and_list(never)) if not never.is_empty() else ""]


## The standing lantern and the glow-lantern, from the data (on the fire page).
static func _lantern_words(defs) -> String:
	if not defs.has("structures", "standing_lantern") or not defs.has("structures", "glow_lantern"):
		return ""
	return ("\n\nA [b]standing lantern[/b] (Build: a lantern on a pole) throws its light further than a torch and burns charcoal only, a lump every two nights or so; it goes out at sunrise and lights again at sunset by itself, and the household keeps it in charcoal. " +
		"A [b]glow-lantern[/b] (Build: a staff with stones about its foot) is never fed: cast Hearthglow or Glimmer into it from beside it and it shines for nights on end, out by day as the lanterns are. The cast costs what casting costs, and strains the land as casts do." +
		(" An oaksinger can sing one up from a living tree instead (a lantern-staff), and sing any glow-lantern awake without a spell: see Magic, Oaksinging." if defs.has("structures", "sung_lantern") else ""))


## The climb over a wall in a fight, from the data (on the fighting page).
static func _climb_words(defs) -> String:
	if not defs.has("structures", "stone_wall"):
		return ""
	return "\n\n[b]Climbing a wall[/b]: when the way round is long, a fighter outside climbs: a palisade quickly, a [b]stone wall[/b] slowly (raise a palisade to stone from its sheet, as a hut to a stone house). While climbing they can't strike or shoot, and are easy to hit, so raiders make for the gate. Beasts never climb.%s" % ("\n\n[b]Trenches[/b]: a trench stops nobody, but it is slow to cross, whoever you are. Dug along the outside of a wall, it holds attackers in front of your archers, or sends them round to the gate. It needs only digging, and fills in over the years unless it is mended." if defs.has("structures", "trench") else "")


## The hours a standing torch burns on one firewood, from the data.
static func _torch_hours(defs) -> int:
	if not defs.has("structures", "standing_torch") or not defs.has("items", "firewood"):
		return 0
	var d: Dictionary = defs.get_def("structures", "standing_torch")
	return int(round(float(defs.get_def("items", "firewood").properties.fuel) / maxf(0.0001, float(d.burns.fuel_per_hour))))


## 0.75: the player's stance cards (sim/systems/cards.gd, view/stance_cards.gd), on the Stances page.
static func _card_words() -> String:
	return ("\n[b]Stance cards[/b] are stances of your own making (Stance → Make and change cards; up to %d, each named). " % Cards.MOST +
		"In a fight a card is read from the top each round, and the first part that applies is what you do that round:\n" +
		"1. [b]Opener[/b]: one or two spells cast on yourself as the fight begins (Bulwark, Steadfast, Dread, Ward).\n" +
		"2. [b]Reactions[/b], three, the top one first: when something happens (an ally is hurt or down, an ally hand to hand has no ward, you're badly hurt, a foe is casting or running, your side is outnumbered), do something (mend, knit, treat, give a remedy, ward, raise an aura, go for the foe, stand over them, step back, run). A heal goes to whoever needs it unless you set it to only if in reach. A reaction that can't act this round gives way to the next.\n" +
		"3. [b]When a foe closes[/b]: charge, stand ground, keep distance (step back from a foe that comes close, still striking) or flee.\n" +
		"4. [b]Attack by distance[/b]: what to strike with when the foe is beside you, a few steps off, or further: hand to hand, sling, or bow, or a bolt you know.\n" +
		"5. [b]Otherwise[/b]: sling or bow, close, and strike, wait, or guard the most hurt of your side.\n" +
		"Every spell on a card can be told to stop below a quarter, a half, or three quarters of what it costs (rest, warmth...), so a fight doesn't leave you spent; nothing on a card casts what would leave you in danger. Without a card, your stance stops every spell (its bolts, wards, and unweaving) as a card set to a quarter would. In a fight a line over the log warns you when the next cast would leave you exhausted or hypothermic, and when it has. " +
		"[b]Ready-made cards[/b]: the Stance sheet also has a card for each way of fighting (Aggressive, Defensive, and Protective, each with melee, ranged, or magic) and Flee. To fight to knock out rather than kill, make a card of your own with Knock them out when an enemy closes. They are picked the same way, and a hold shows a card's settings, but they can't be changed or removed: to fight another way, make a card of your own (a new card starts as the one you fight by). Exactly one card is lit: one of yours or a ready-made one. Tap a card to fight by it; in a fight the Stance icon on the top row opens the same sheet, to switch cards. A card goes before a formation.")


## Children at home (sim/systems/children.gd), from the data.
static func _children_words(defs) -> String:
	var ch: Dictionary = defs.config.chronicle
	return ("[b]Children[/b]: a couple living together in a village may have a child while they are young enough, fewer as the elder ages, and only with a bed free at home: a child needs a bed of their own from birth. A couple with no bed free builds one, and so must you to have a child. A couple who sleep under one roof have children more often than a couple who sleep apart. Fewer are born as the world fills. " +
			"A child lives at home: first a baby, kept in the home day and night, then a child playing about the home by day, then a youth. Until they are grown they need nothing from anyone but their bed, never fall ill, are never hurt, and never die; nothing is asked of them, and they go where their parents go. An orphan is taken in by another household (you may be asked); children left alone in an emptied village go together to the nearest village with a bed for each. " +
			"At %d they come of age, keep their bed, and take up leanings and purposes of their own. A child born to you opens a card: name them, or keep the name they were given; tap any child for who they are and their parents. ") % int(ch.come_of_age_years)


## Minting (sim/systems/mint.gd), from the data: silver, the die, the mint, striking, and what it costs.
static func _mint_words(defs) -> String:
	var strike: Dictionary = defs.get_def("processes", "strike_coin")
	var die: Dictionary = defs.get_def("processes", "forge_die")
	var smelt: Dictionary = defs.get_def("processes", "smelt_silver")
	if strike.is_empty() or die.is_empty() or smelt.is_empty():
		return ""
	var coin := 0
	for o in strike.get("outputs", []):
		coin += int(o.qty)
	return ("\n\n[b]Silver and the mint[/b]: a map has one or two silver veins, or none, deep in the hills far from any village, grey-white seams in a hill's face. Dig it from beside the face with an iron pickaxe (Do); a face is spent for a month after. " +
		"Smelt the ore into an ingot at a forge, from smithing %d. A coin die is cut at a forge by a smith of %d, and may crack under the hammer. The mint is a plan, found in ruins or bought from a market town's trader. " +
		"Only the head of a village strikes coin, at its own mint, with the die in the pack or the mint's store: an ingot makes %d coin. " +
		"Every coin struck makes all coin worth a little less, so prices in coin rise for everyone. " +
		"Villages near enough to make a pact with yours that have no mint take it ill: their heads think less of whoever struck it, and enough of it is a grudge, and a raid.") % [
		int(smelt.get("requires", {}).get("skill_level", 0)), int(die.get("requires", {}).get("skill_level", 0)), coin]


## 0.99 (sim/systems/chest.gd): personal chests, from the data.
static func _chest_words(defs) -> String:
	if not defs.has("structures", "chest"):
		return ""
	var d: Dictionary = defs.get_def("structures", "chest")
	var kg := float(defs.get_def("items", "chest").get("weight", 0.0)) if defs.has("items", "chest") else 0.0
	return ("\n\n[b]A chest of your own[/b] (Build → Chest) holds %d kinds of thing and stands indoors, in a hut, a house, or a roofed store. Only its maker opens it: the household never eats, builds, trades, or tidies from it, so a fine cloak for winter stays put. Beside it, Pack & Storage has a Chest tab: Take, Store, and Take it up (the chest and all that's in it into your pack, %s kg for the chest alone; set it down again indoors from Do). " +
		"Villagers keep chests too. Someone else's chest is locked. It can be [b]broken open[/b], which takes a while, and anyone of theirs awake nearby hears it, or [b]carried off[/b] whole, if you can carry it and all that's in it; either is stealing, and the sheet asks before it does anything. When a chest's owner dies, it passes to their household.") % [int(d.storage.slots), _num(kg)]
