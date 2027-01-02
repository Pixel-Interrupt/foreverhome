extends RefCounted
## What changed, release by release: Menu → Changes (view/changes_screen.gd) shows it. This is
## the one place the game shows its history; Help says how things work now, with no versions.
## Each release adds one entry AT THE TOP: its major.minor ("0.61", patch releases folded in;
## 0.79.1: a patch release the designer names gets an entry of its own, "0.79.1", above its minor),
## a short name in the game's voice, the date it shipped ("" until it does), and 1-6 bullets in
## plain words: what you can do now or what changed, never how it was built or who asked.
## tools/ui_changes061_check.gd holds the newest entry to the version in export_presets.cfg;
## tools/check_patch_notes.gd holds the bullets to plain words (no version tags, no provenance).

const RELEASES := [
	{"version": "1.7", "name": "Salve and Splint", "date": "2027-01-03", "bullets": [
		"Some villages live by healing. The badly sick and hurt walk there from all over, stay till they're well, and pay or owe for it, and you can too. Their healers go out to the sick they hear of, and sell medicine. A fever or a broken bone now takes a practised healer: Medicine 5.",
		"Strike out with a band: load an oxcart with food, ask who you like to come, your partner too, and found a village past every border. Warlike villages a long way off send guards for more pay, and a caravan with nobody for hire says why. Your caravan waits while you trade, then keeps together till it's home, and people get off a boat or a cart when they've somewhere else to be. Bandits on the road take animals too. In a big fight, a few people shout for their village.",
		"Explore has a tab for each kind of place, and lists ruins you've only heard of. Villagers use the maps on their watchtower and stop believing rumours the maps disprove. When one of your villagers posts a map, you see it too.",
		"People who follow a god come when it's called to prayer. Shields come out good or fine, as weapons do. People tired of the same food eat something different, and whoever missed the last feast holds one when there's plenty. Villages finish more of what they start, scribes finish their plans, and a quarry keeps its worth beside a pit.",
		"Forges, hearths, and shrines light up when somebody is at them, and earth, fields, and bridges vary from tile to tile. Villages should stutter less.",
		"The tutorial dream points to what it asks for, lets you finish each step, and has new visions. Talk shows at a glance who is a friend, a partner, or holds a grudge. A row that opens a page no longer looks like a button, and you can turn down all lessons at once. Build lists the building you last placed first, so you can plan several in a row.",
	]},
	{"version": "1.6", "name": "Sword and Purse", "date": "2027-01-01", "bullets": [
		"More bandits, and they watch the roads and weigh up what you carry. Hire guards for a caravan from any village with fighters to spare, or hire yourself out as one. Spy out when a band means to attack. Villages dig trenches in front of their walls, and those that know stone build in stone.",
		"Fed and safe, people go after what they want. A smith goes to the forge, a lonely village holds a feast, and somebody in love goes to live with them. Your village takes up the project most people push for, and you can push for one too. The keeper of your own market stall sells what you leave there.",
		"The land comes to look like the village on it. Woods close in round singers, digging browns the ground and fouls the water, and game keeps away from smoke and scars. Loose animals walk off and can be found again, and wild fruit trees bear in summer and autumn.",
		"The dead come back as who they were, with unfinished business. Take too much game from a sour land, and the game comes back too.",
		"Forestry, Mining, and Fishing are skills of their own, and everyone can gather and hunt. Learn a colour and you can dye any garment of wool or linen, from a cloak to felt boots. Make a pikau pack, a small one of rabbit pelts. The dream starts in the woods, with a first hunt.",
		"You find your way to a village once you've been there or been told where it is. The map shows a rumour's kind by its colour, Talk says why somebody likes or dislikes you, and Kindness suggests what would help. Take all empties an oxcart, your caravan ends when it arrives, and a new character chooses their own nature.",
	]},
	{"version": "1.5", "name": "Ox and Furrow", "date": "2026-12-30", "bullets": [
		"Build an oxcart, hitch a cow to it, and drive a heavy load along the roads. Woods, rock, and water stop a cart, so roads and bridges bring trade: villages build bridges, drive carts and animals to market, and pass goods on from one village to the next. News, under Prices, says how long the way is to each village on foot and by oxcart.",
		"Farmers save good and fine seed for bigger harvests. A field sown with the same crop year after year breeds a blight that knows it. Plant fruit trees and orchards, and villages plant in their own way. A pen shows whether its pasture can feed the animals on it.",
		"Loose rubble runs out, and then stone has to be dug or taken from ruins. Smelters run hot, and scarred land makes spells and Oaksinging fail. Hide and leather make boots and gloves, and a maul is a weapon only.",
		"People turn bandit for a reason: greed, hunger, envy, or being cast out. Traders bring word of bands on the road. Sharing what you have keeps your neighbours honest.",
		"Fine clothes raise how people see you, and villages light lamps at night. The sung lantern has a new picture, by Foreverhome AI, and Credits names who made each one.",
		"Sell part of a stack, and sell maps, plans, and what you're wearing. Craft, Cast, and Build keep the filter you pick, need cards give each cause its own line, and villagers no longer stand about waiting to lay a field with no room for it. End a wall with a lookout or a turret, and a gate in a north-south wall stands open side on."
	]},
	{"version": "1.3", "name": "Market Day", "date": "2026-12-28", "bullets": [
		"A village with a market stall holds a market day, and traders come from near and far. Leave goods with the stall keeper to sell while you're away, build a warehouse to keep them longer, and buy where a thing is cheap to sell where it's dear: the Prices sheet starts with your own village.",
		"Villages that deal often become trading partners: better prices, shared news, and visits. Neighbouring villages' traders walk over and wait by your store, and mapmakers post their maps for others to learn from.",
		"Grow or gather woad, madder, and weld (look for them growing wild in their season), and dye cloth blue, red, and yellow. Dyed clothes and wall hangings are worth more, and villagers wear their colours.",
		"Talking to someone is sorted into tabs, with Chat always under your thumb. The other sheets have their tabs at the bottom too, with pictures on them, and what you have shows green and what you lack red. Notifications wait behind an open sheet unless they're urgent.",
		"Villagers fetch wood instead of crowding one fire, sleep in their own beds, and ease off digging once their land sours. Some grow used to being alone, and a few like it best. Your dog joins the fights you start.",
		"A smelter has a switch: on, it chars the firewood you load by itself. Digging may strike a seam of coal, and a handaxe fells a tree badly but leaves a hand free. Beginners learn quickly, while mastery takes years.",
	]},
	{"version": "1.2", "name": "Steel and Spoil", "date": "2026-12-25", "bullets": [
		"Tools wear with use and break in the end: a stone tool lasts about a season of steady work, an iron one about a year, and steel a few years. Weapons wear in fights, and villages buy the tools they can't make.",
		"A skilled smith forges steel from iron and charcoal, and a smelter turns ore into iron faster. With a pickaxe on you, dig out open ground for stone and ore: the land stays scarred for decades. New seams of ore turn up in the hills.",
		"Villages make goods to sell for food, send caravans to whoever pays most, and send work parties to the nearest ore. A smith's household that is short of food feeds itself before it forges.",
		"A sumpter pack of poles and hide carries twice what your back can and barely slows you, and villagers take them on trips. Bands set out with a day's food and water each, stay out longer, and ask you before they head home, waiting for morning if you're asleep.",
		"After a night's sleep you may dream of something you met lately, such as a sickness, wolves, or a band camped nearby, and wake knowing more about it. Your village keeps you as its head while you're away in another land, the away card tells of raids, and an obituary says who dealt the fatal wounds. Search News for goods to buy.",
		"The Wait button says what a tap will do, the Health sheet explains each thing affecting you, and the year sheet reads more plainly. Tap the date to see the whole status line. A writing is used up once read, coracles cost more, and wolves hunt wild herds all year. A new character picks where to begin on the world map, any land of your line's included, and every people may choose any skin.",
	]},
	{"version": "1.1", "name": "Track and Trap", "date": "2026-12-24", "bullets": [
		"Look for tracks in the woods and footprints lead toward the nearest game: the better the hunter, the further they see. Fish traps fill like snares, nets catch more fish, and housemates check your traps on their morning round.",
		"Rabbit pelts make a fur hood and a pelt cloak, hazelnuts gathered in autumn keep through the winter, and bringing a deer or a boar home warms your housemates to you.",
		"A village gathers as far as its border reaches, and tents and campfires no longer push a border out. Oaksingers sing living trees into a thornwall, with gates of its own.",
		"Social has a practice game, arrows stay stuck in the targets, and Raise the wall scores how high you stack. Lessons give fewer levels, every skill has something a beginner can do, and nobody learns from you while you sleep.",
		"A coracle holds a heading like a longship. The family sheet is a family tree, someone's partners live together under their roof, and villagers befriend stray dogs.",
		"A bar shows the game loading on the title, the status row sits closer to the weather, and young trees no longer cover old forest. The dream's visions are fuller, you can't cook at a hearth you aren't let into, and an imported world is checked more carefully. Band orders work again, and meat your pack can't hold is left on the ground.",
	]},
	{"version": "1.0", "name": "Home at Last", "date": "2026-12-23", "bullets": [
		"Where a land lies on the world map sets its weather: the north is cold with rare droughts, the lands by the equator are hot and often dry, and those between fall in step. The world picker shows each row as it is.",
		"Villagers help whoever needs it most, so a starving neighbour comes before the harvest. They seek company once they're lonely, a well-off village makes cheese and goods to trade, and a village with time to spare takes on a project of its own.",
		"If you choose the dream, a few short screens set the scene first. Its visions are fuller: villages that look lived in, raiders burning a village, traders landing at a river market, and wolf hunters cooking at their camp.",
		"Lessons take half as long and teach as much, the practice game shows the whole lesson's bar, and only a lesson's first game waits for a tap. Nobody comes with an offer while you're in a lesson, nor straight after another. Whoever stands in for a village's head makes its decisions, but its covenant, its guests, and what it's about wait for the head.",
		"Statuses such as Drenched sit on a row of their own, coloured by how bad they are, and you dry off in the sun or under a roof. Chests are made under Craft, calligraphy is written on parchment, and a spell cast from the Cast sheet closes it so you see the spell.",
		"The title's music starts at once and carries on into the game. The game is ready sooner, big villages draw faster, and someone you attack is never called to your side. A sprung snare shows a little drumstick, housemates see to yours, and cats and dogs eat salted meat and fish. Your dog comes aboard any boat with you, rides in your lap, and eats from a longship's hold.",
	]},
	{"version": "0.99", "name": "Apprentices", "date": "2026-12-23", "bullets": [
		"A new character picks an apprenticeship: any one skill at level 1, the hollow art included, with a first thing to do with it and word of a master to learn from. The dream teaches, but nothing from it carries over. Villagers coming of age pick one too.",
		"Chats wear thin: each more with the same person in a day counts half the last, and by the fourth they've had enough of you until tomorrow. Stories and obituaries count the trees and bushes someone planted on a line of their own. When a fight starts near you, a toast says why: someone driven out, an ally defended, or raiders.",
		"Store water, firewood, food, or feed in another household's store, or feed their fire, and it counts as a hand lent. Villagers bring their neighbours loads when they run short. A promised hand with work that stalls for want of what nobody can get (thatch in winter) is no longer a broken word.",
		"Ask to be friends shows your chance. Friends ask you to teach them what they want, most of all what their village lacks, and villagers ask each other. Orphans only join your household if you say yes, brothers and sisters together.",
		"Make a chest from poles (under Craft) and keep it indoors: only you can open it, so your good things stay put. A thief may break one open, loudly, or carry it off whole. Know the hollow art, and your stance can make foes pay for your bolts, beasts included. Wounded game runs slower. Ruins hold written recipes as well as plans, most often for a craft nobody still knows. Firewood, a torch, or a writing in a pile or store beside you does as well as one in your pack for the fire or a light.",
		"Oaksinging's practice game is a tree you sing shoots out of, and each song costs a little water, warmth, or food as well as rest. Snares go where the rabbits are. Stance cards take a picture of your choosing. The menu, News, and Help are tidier, pets' names are blue, and your own name shows green from the start. How you are (damp, sick, or warded) has its own coloured row under the weather, and the calligraphy page is parchment. Lamps, fires, crops, and saplings each keep their own pace, and the Health sheet says what helps you right now. A hide cloak sheds some rain, and you can build over young saplings. Minigames wait for a tap to start, and a spell cast from the Cast sheet closes it so you see it land. Big villages are smoother to walk through, and coming back to another land tells you what happened there while you were gone.",
	]},
	{"version": "0.98", "name": "Their Mark", "date": "2026-12-22", "bullets": [
		"A life story now tells what someone left behind: the people they healed and the children those people had, the raiders they stopped, how long their harvests fed the village, and the places they raised. Villagers' stories too.",
		"Search the obituaries by name, and see each person's partners and descendants. While a song plays, its title, artist, and licence show at the top of the screen.",
		"Storms drench anyone caught out in them, and the drenched warm up slowly: villagers head indoors. Empty villages fall to ruin faster, and longships must be learned: taught, studied, found, or bought.",
		"When a housemate leads the household out against a band, you're asked along. Villagers supplying a plan no longer carry its poles back and forth, and their paths join edge to edge.",
		"Oaksingers sing a lantern-staff from a living tree and wake a glow-lantern with song, all year round. Menu → Try as a new player sets your world safely aside for a fresh start, and brings it back unchanged.",
		"Your dog eats from the stores at home when you're near them. Companions and pets are \"they\", every sheet opens full height, and a toast waits just above Close while a sheet is open.",
	]},
	{"version": "0.97", "name": "Struck Coin", "date": "2026-12-21", "bullets": [
		"Strike your own coin: dig silver from a rare vein, smelt it into ingots, and, as a village's head with a mint and a coin die, strike ten coins from each. A mint's plan is hard to come by.",
		"Every place is a village like any other. A new world begins in a village of its own kind, among people who don't know you yet: you join them, and they choose their head as any village does. It keeps its own name, in its own tongue.",
		"Moving a burial ground is real work, block by block, and grounds may lie in the woods among the trees. Singing a forest path tires the singer, and a village's head may send away someone the village can't abide.",
		"Villages short of food forage and hunt before they trade for it. Charcoal needs no plan, naps rest you half as well as sleep, and the tending toast says when a drought is why.",
		"Obituaries can show only the people you've played, glow lanterns shine for days, bridges take more to build, and a villager's Talk sheet shows how they look. Menu → Faith shows every change to your favour, and why.",
		"A band trip says plainly where you're headed and who's with you. A heartwood mace and a maul crush through armour.",
	]},
	{"version": "0.96", "name": "Seekers", "date": "2026-12-21", "bullets": [
		"Seek a teacher: lead a band to find someone who can teach a skill nobody at home knows, while someone you trust minds home. Learn, and bring the skill back. Villages send seekers of their own.",
		"Set snares in the woods and meadows, and come back for the rabbit before a fox does. Small game takes a sling or a bow, and lives among standing trees: fell the woods and it leaves. A stray you feed stays near where you fed it, and sneaks meat from the stores when it's hungry.",
		"Choose your god, or none, when you make a character; leaving a god later costs you. See yourself in your gear on your character sheet, and the Almanac says how to treat each sickness.",
		"As a village's head, you say who may move in, who is sent away for breaking its covenant, and who must leave, and only you rename it. The burial ground shows on the map with a marker stone: tap it to move the whole ground.",
		"Ready-made stance cards: Aggressive, Defensive, Protective, or Flee in one tap. News finds the healers, smiths, teachers, and traders you've heard of; some tales of ore are just tales, and villages send prospectors to find out. Village smiths smelt ore into iron and forge iron tools.",
		"A full pack doesn't stop a harvest: the rest goes on a pile. Piles weather away, buttons show what you have as well as what you're missing, and borders meet instead of overlapping. Oaksingers sing forest paths through the trees without felling any.",
	]},
	{"version": "0.95", "name": "The Woods Creep", "date": "2026-12-20", "bullets": [
		"The woods creep: trees and berry bushes spread slowly, forest floor fills the ground between trees, and nature takes back fields and villages left empty. Lay forest paths, as hunters' villages do.",
		"Hidden caches stand as glowing cairns: walk up and open one to see what's inside. The Sower, the Green, and the Anvil warn you before a taboo breaks.",
		"Learn Oaksinging to sing a felled stump into a young tree, and a living tree into a spear, a mace, bark armour, an Oaksung longbow, or the Oaksung Glaive: the tree becomes a sapling to tend. Every land has someone who can teach it.",
		"Fighters with a weapon parry blows, and bold or Aggressive ones strike right back. Two-handed weapons hit harder, and shields catch arrows and sling stones, but may crack doing it.",
		"Walls keep everyone out: build a wooden or stone gate on a wall to let friends through. Take a chore on yourself from the chore board, and a flag marks where.",
		"Lie abed to shake off sickness sooner. Villagers sow only what will ripen before the frost, and a village that fells no trees fetches its wood from beyond its bounds. Salt always goes on a full batch, everyone takes back what they dropped for a fight, and traders no longer arrive overloaded.",
	]},
	{"version": "0.94", "name": "The Village Goes On", "date": "2026-12-19", "bullets": [
		"When your character dies, look back on their life, then begin again: make a new character as you made your first (name, people, looks, and aim), or take up a villager's life.",
		"Begin in any village here, or pick one on a land your line has never lived on. A new character starts with their own map, flags, and book of villages.",
		"A failed spell's price, attribute point and all, wears off after a season. Villagers work out spells alone, poison out of a grudge (catch them at it), and make tents for long trips, as you can.",
		"When a head dies with you next in line, you're asked first. Walls turn raiders, guard villages sit inside a palisade ring, and a handcart is dropped where you stand when a fight starts.",
		"Temples stand on three by three, the shrine at their heart. Fishing, guard, and healer villages look their own, and rabbits and deer come for young plantings: walk near and they bolt.",
		"Feed a hut's fire from its store, see a person's culture on their sheet, and hear when you fall ill, get better, or break a snare. Planting is for spring, and belt draughts leave the pack list.",
	]},
	{"version": "0.93", "name": "Cute Villages", "date": "2026-12-18", "bullets": [
		"Villages look like what they are: smiths by the hills with a bare yard, hunters in the woods, traders and fishers on the river with a landing, and a small green at the heart of every one. Villages nobody lives in have grassed over.",
		"New villages pick a spot that suits them, and when you strike out, the card tells you what kind of village a spot is good for.",
		"Every village has a culture (Saxon, Gaelic, Norse, Elvish, Orcish, or Dwarven), and its people are named in its tongue; a child takes the culture of the village they're born in. A new character can pick a name from any culture, or type their own.",
		"Offers and requests open in the middle of the screen, clear of the pad, and ignore a stray tap for a moment. If a head stands down in your favour, you're asked before you're made head.",
		"Plan a path as you walk and your household lays it; clearing trees for a path keeps its progress. Reeds count as water to drink from, and taking up a path shows a spade.",
		"Bands on a trip show a flag on the minimap, pens are drawn as fences, a stone axe can be wielded, salting takes any number, a saved input grows less likely each time in a row, and a new character knows only their own corner of the map.",
	]},
	{"version": "0.92", "name": "Far and Wide", "date": "2026-12-17", "bullets": [
		"Send a band to explore: they search ruins and old sites, or go out a gate and come back with word of the land beyond. Curious villages send their own.",
		"Make your band permanent: camp in the wild where you stand, take people in, ask villages for tribute, then found a village once food is stored, or join one. A new trip, Tend, takes your healers to a village with sick.",
		"Bands pack for the trip from home's stores (yours is offered with one tap), and a hide or leather potion belt lets you drink a draught in a fight without losing your turn.",
		"Every land has teachers of smithing, medicine, and magic, someone who can build a forge, and one village that is well off. Wolf packs keep together and hunt as one.",
		"The maps are old parchment under a hand-lettered title: lands you've been to show their real ground, summer where you are and colder toward the world's ends. What's on your screen is what you've explored.",
		"Raiders take the quickest way in, over a wall or round it. Teaching reads as what you'd do, and a stranger keeps their god to themselves until they think well of you.",
	]},
	{"version": "0.91", "name": "Plain Sight", "date": "2026-12-16", "bullets": [
		"Anything you can't do right now waits in a red group at the bottom; ordinary groups are blue, and every action has a picture.",
		"Menu → Settings holds music, sound, and a switch to draw your name in green, easier to spot at night. The bell turns orange when there's something new; Zoom shows + or −; Pack is now Pack & Storage.",
		"Sheets say more: whom someone worships, what ails the unwell, what someone wants, your own family, and how many days of food you carry. Talking to someone fills the screen, and Treat says when it's too late.",
		"Leading a band? Band status, under the menu, shows what each of them needs and is doing, and your orders. Bands can go foraging or fishing, and hunters stay close beside you.",
		"Snaring small game needs a snare: one pole makes it, and now and then one breaks. Magic is taught until it's learned, scrolls are read from Cast, and your story remembers the lands you've left.",
		"Everyone walks four ways now, beasts too. Building on trees takes longer and clears them; an idle forge banks low; a full pack drops what you cut in a pile; carcasses rot away; the minimap shows what's been built.",
	]},
	{"version": "0.90", "name": "Fire in the Hands", "date": "2026-12-15", "bullets": [
		"Witchfyre: a new spell that sets you aglow for an hour. Cook food on your own hands with no fire, at a little warmth a meal.",
		"While it burns, anything that strikes you in hand is burned back, all by itself.",
		"Villagers who know it cook their meat with it out in the wilds when they're hungry and no fire is near.",
		"When a band founds a village on ground you built, they ask whether you'll join it or stay where you live.",
	]},
	{"version": "0.89", "name": "Draughts and Doses", "date": "2026-12-14", "bullets": [
		"Healing draughts: brewed from bloodberries and woundwort, drunk in a fight when you or anyone carrying one is badly hurt, all by itself.",
		"Villagers carry a draught when wolves or raiders are about, and bands take them along when they set out.",
		"A healer with a fitting remedy in hand can treat later, and a sickness treated that way is over sooner.",
		"Remedies never spoil.",
		"Villages with nobody to brew keep a few doses for winter, pay well for them, and send to a neighbour when short. Traders from afar bring some to sell.",
	]},
	{"version": "0.88", "name": "Good Days", "date": "2026-12-14", "bullets": [
		"Mood can rise past content: a safe home, friends, respect, comfort, and something to live for lift it, and thriving people learn faster.",
		"A fed cat or dog helps its household feel they belong. Paths laid about home are a comfort, and a well-paved village joined by road to its neighbours draws more people.",
		"Neighbouring villages trade for what they lack, and your villagers ask before taking your goods to market. Pack opens the store you're standing on, and repeated taps on Trade don't trade whole stacks.",
		"Preserved food keeps as long as it really would: salted fish for years, salted meat over a year, smoked food less. Quilted jerkins are the warm ones, leather turns more blows, and leather studded with iron turns the most.",
		"Taking a boat that isn't yours is stealing, and a bold owner may come at you for it. Only a village's head opens its beds and stores to travellers, as its ways and the times allow.",
		"Learning the hollow art warns you first: it can't be unlearned, and no god will have you after. A friend's sheet says which god they follow, and praying has its own scene under your god's stars.",
	]},
	{"version": "0.87", "name": "Salt and Embers", "date": "2026-12-13", "bullets": [
		"Light keeps you safe at night: wolves won't take anyone on lit ground, and raiders go for stores left in the dark.",
		"Salted meat and fish keep for years. Villagers keep back the grain their hens need, and couples sharing a roof have more babies.",
		"Raze a village and its survivors may band together for revenge. A head with a deep grudge may raze and salt a beaten village too.",
		"The chapel is gone: the day of prayer gathers at a village's best shrine. Stone paths only run to real buildings, and bands camp further from borders.",
		"A carved oak d-pad, a new stance icon, and cart chips that show the load and the pace it costs you. Held help fills the whole sheet.",
		"New people take Gaelic names, and so do new villages. A band you build beside can found the village without you there, and the stone fishing rod is tied with reed rope.",
	]},
	{"version": "0.86", "name": "Hollow", "date": "", "bullets": [
		"Dark magic is now hollow magic. It taints the land for years: crops fail, lights dim, and the world greys as you draw near.",
		"People who live with the taint slowly turn hollow and come to accept it; those who won't, move away. Ashroot still grows there.",
		"Villagers quarry from rubble as well as rock, bring the stone they carry first, and give up plans nobody can supply. Loose game in a village gets hunted.",
		"You need level 20 in a skill to teach it. Talk shows how far a lesson has come, then offers to improve them once they know it.",
		"Spells leave a trail, a splash, and an afterglow. Music plays on through fights, hides tan into leather, and working tired slides toward plain work.",
		"Taking down a god's shrine displeases it and burning one angers it. Traders deal at a village's market stall.",
	]},
	{"version": "0.85", "name": "Good Neighbours", "date": "", "bullets": [
		"Villages build inward round their green, with fields, workshops, and homes each in their own quarter, and palisades where the roads leave.",
		"Villages send their own people to trade with each other, and traders from far off carry what their home really has to spare.",
		"Realm shows your own village and everyone in it. The forge burns firewood or charcoal, as you choose, and each god's prayers have words of their own.",
		"A few open-hearted people take a second partner, and you may too.",
		"A hammer speeds building, quarries help wherever you work beside them, a head can send a reeve for dues, and bands that stay put may found a village.",
		"Raiders go where they can win, and dark magic is taboo to every god. Placed glimmers light the night.",
	]},
	{"version": "0.84", "name": "Hearth and Covenant", "date": "", "bullets": [
		"Children are born and grow up at home, where you can see them, and a household needs a free bed for a new one.",
		"Every village keeps a covenant its head chose, such as no felling living trees. Break it and people think less of you. You can leave your village, or challenge its head in a test that suits the place.",
		"A new character can dream first: a small, safe island that walks you through the basics. Only the skills you learn there come with you.",
		"New lands start better fed and have names of their own. Raids come from strong villages rather than starving ones, and villagers cook porridge and bread.",
		"Waterways join up, so you can sail across a land and on to the next. The longship has a wider sail and keeps to four headings, and your band can take to the boats and follow you.",
		"Each god has its own card, and its stars glow over its shrines. Helping build for another village earns thanks for your share, the store shows the fodder put by for winter, and your aim in life is now your purpose. You can strike out anywhere outside a village's border.",
	]},
	{"version": "0.83", "name": "Strike Out", "date": "", "bullets": [
		"Strike out on your own: build a roof, a fire, a store with food, and a field far from any village, and when the place draws enough you're asked whether to make it a village of your own.",
		"Name it yourself, or take a suggested name. You head it, and it's your home from then on. Not ready yet? Realm says what's still missing.",
		"A village you found is like any other: traders call, heads make pacts with it, its border grows, and people may come to live there.",
		"Your band climbs aboard the longship with you and steps off with you, and a caravan can set out beyond the gate with just you.",
		"Out with your band, everyone sleeps in the camp's free shelters, eats from one another's packs, and lends a hand when asked. Defensive strikes any foe in reach and runs to a friend's aid.",
		"Watchtowers say which way trouble is coming from, shrines show their god, crows take flight, cooking, drying, and smoking go four at a time, and the dead can be buried where they fell.",
	]},
	{"version": "0.82", "name": "Magic Expansion", "date": "", "bullets": [
		"Spells grow with use: now and then one gains a new way of working, such as a firebolt that sets its target burning. What it has grown shows on its row, and makes it a little dearer.",
		"In a fight each spell needs a few rounds to gather before it can be cast again, so no more firebolt after firebolt. The Stance sheet says when each bolt is ready.",
		"Offer to teach from Talk: a skill, magic, a spell, how to build or make something, or the dark arts, to anyone who lacks it. Offer the dark arts with care: a refusal is remembered.",
		"Buttons show icons and numbers instead of sentences, and folds look like folds. History keeps only what mattered, and it and the obituaries open in a moment.",
		"The longship is three tiles long, with a crew member at the bow, the helm, and the stern. It swings round its middle, and only the middle needs water under it.",
	]},
	{"version": "0.81", "name": "Gods of the Land", "date": "", "bullets": [
		"Six gods are known everywhere: the Sower, the Green, the Shield, the Quiet, the Anvil, and the Mender. Each person follows one, or none.",
		"Choose your god, or none, on the Character sheet. Talk shows whom others follow, and each chore board who follows whom there.",
		"Offer at a shrine of your god once a day, and pray, to win its favour. Now and then a prayer is answered.",
		"Each god has a taboo. Break your own and you lose favour, mood, and the regard of those who share your faith.",
		"Followers raise shrines to their gods, from a few sticks to a shrine and then a temple.",
		"Sharing a faith draws people together: at home, in moving to a new village, and in agreeing pacts and levies.",
	]},
	{"version": "0.80.1", "name": "Loose Ends", "date": "", "bullets": [
		"Names over a crowd don't run into each other, and your own shows when someone stands on you.",
		"Villagers finish the handcart they start instead of wandering off to fetch something.",
	]},
	{"version": "0.80", "name": "Here Be Dragons", "date": "", "bullets": [
		"The world goes on past the edge of the map: walk off it and you come to the next land, with villages and people of its own. A land you leave carries on without you and catches up when you come back; the land map shows the whole world above it.",
		"Those following you, your band, and the animals at your heel come along. Send a band home from Talk, or leave home from the Menu and settle in another land. Skip 100 years is gone: for a fresh start, set out for a new land.",
		"Give your band orders when you're out: follow, feed yourselves, make camp, break camp, wait, or free time. Bands on the move keep a loose order, fighters up front with the leader, and archers and casters behind, and fighters sent to help you take your orders too: follow me, defend, or go home.",
		"A cleaner fight screen: Menu, Zoom, Formation, and Stance along the top, a short fight log and your needs with HP at the bottom, and one big Fight/Pause button.",
		"Collapse in a fight and you drop where you stand until you wake: your side has to cover you. The fight screen warns before a cast would leave you exhausted, and the usual stances stop casting short of it.",
		"A friend's Talk sheet shows their mood and what's weighing on it, and Calm now eases someone in a bad spell.",
	]},
	{"version": "0.79.3", "name": "Cleaning House II: Electric Boogaloo", "date": "", "bullets": [
		"No more saving while you walk or wait: the game saves when it pauses, or at most every five minutes at a stop. The map catches up quicker, firelight at night is far cheaper to draw, and Settings has a Performance log switch.",
		"Companies are gone. Bands, your own band, and its trips stay as they were.",
		"Animals feed themselves from the stores at home. Nobody mucks out, spreads manure, or tends them any more; milk, eggs, and young come as from a well-kept herd.",
		"Hearths and torches take a few days' fuel at a time, villagers dress for the season as they wake, and they arm for a fight or an outing and change back once home.",
		"In a formation, those who go in hard charge once the foe is near, and a wedge goes in all together. A stance card does just what it says: no wards or bolts it doesn't ask for.",
		"Raiders come in from the edge of sight together, and you're warned which way they're coming. Your life's aim says what it asks and how far along you are.",
	]},
	{"version": "0.79", "name": "Cleaning House", "date": "", "bullets": [
		"Walking through a busy village no longer stutters as the map is drawn ahead of you.",
		"Waiting in a busy village is lighter: villagers weigh their jobs more cheaply, and the hourly news and spoiling no longer catch on one frame.",
		"The clock no longer runs on by itself after you let go of the pad.",
		"Less stutter when you start a job, and lighter work each frame for the map, the bars, and the rain.",
	]},
	{"version": "0.78", "name": "Culture War", "date": "", "bullets": [
		"Every village draws people in. Draw grows with its people, its kinds of building, its wealth, its food laid by, and its fields, and a border spreads round it as it grows.",
		"A bigger village whose border closes round a smaller one may take it in. The smaller village yields and becomes a quarter, or rebels and feuds. Word comes days before a border closes.",
		"When your village is taken in, you choose to stay or leave for another. A quarter can break away when its people turn on their head.",
		"Inside a border, bands won't camp, and wolves keep to its outer edge. Traders call oftener, settlers come first, and worn land heals faster.",
		"Realm shows every village's draw, its reasons and trend, its border and its standing, and what would raise your own. The map draws each border as a dotted line.",
	]},
	{"version": "0.77", "name": "Viking", "date": "", "bullets": [
		"Build a longship by the water: it carries three, has a hold, and sails itself along a heading you pick. A coracle of hides and poles carries one.",
		"Bands take weapons, armour, and coin when nobody's awake to stop them, and wear what they take. A band that outnumbers a village demands tribute. They grow when fed and winning, scatter when beaten, and may come by longship.",
		"Each band has a name, renown, and a record with every village: see Realm. Refuse them or beat them back, and they put a building to the torch.",
		"Raise a palisade to a stone wall: raiders would sooner find the gate than climb it. Standing lanterns burn charcoal; a glow-lantern shines on a cast of light.",
		"Set a building alight with a torch. Everyone near runs to put it out, and water helps. A burned building can be raised again from its ruin.",
		"Raze a village and salt its ground: nothing grows or settles there for a generation.",
	]},
	{"version": "0.76", "name": "Alchemist", "date": "", "bullets": [
		"What you live for is a road now: each step brings a title, how people treat you, and something that stays with you. Some roads fork, and you choose the way.",
		"Omens on the land and dreams in the night point toward the next step. They never stop what you're doing.",
		"Working toward your aim brings luck: beginner's luck at first, then good days now and then. Your Character sheet says when luck is with you.",
		"Draw a map of the land you've seen, and read others' maps to fill in your own.",
		"Hidden caches lie out in the wilds, and nobody speaks of them.",
		"When you give someone a gift, what you're wearing or holding is folded away below the rest.",
	]},
	{"version": "0.75", "name": "Fight Your Way", "date": "", "bullets": [
		"Make your own stance cards from Stance: an opening spell, three \"when this happens, do that\" reactions, what to do when a foe closes, what to strike with beside, near, and far, and what to do otherwise.",
		"Heals on a card go to whoever needs them, or only if they're in reach. Any spell can stop when your rest or warmth runs low.",
		"Keep up to five cards and switch between them from the fight bar, mid-fight too. A card leads the fight once it starts, whatever the formation.",
		"Try your cards in the Arena.",
	]},
	{"version": "0.74", "name": "Warm and Steady", "date": "2026-12-06", "bullets": [
		"Smoother in a busy village: people work out what to do a little at a time, so the stutter while time runs is mostly gone.",
		"Nodding off no longer freezes the screen: the night passes behind the sleeping picture.",
		"Households make better clothes for their own, the coldest first and winter's first: wool tunics, quilted jerkins, lined cloaks, felt boots, and mittens.",
		"Newcomers leave a bed free beside someone's partner, and partners sleeping apart move in together when a bed frees.",
		"Laying a path: press the pad a new way to stop laying as you walk; a half-laid tile waits for you when a card or menu interrupts (tap Build to carry on); laying one where you stand clears trees and bushes first.",
		"A switch on the land map hides borders, pacts, and help flags. Red notices are kept for bad news.",
	]},
	{"version": "0.73", "name": "Gear on Show", "date": "2026-12-05", "bullets": [
		"Everyone is drawn with what they carry and wear: the weapon in hand, a shield on the arm, helms, caps, cloaks, and boots. What shows follows their stance and their work.",
		"Enchanted gear glows in its spell's colour, brightest at night.",
		"A band fights as one: everyone in it comes to a fellow's side, closes, and strikes. Housemates always come when one of you fights at home.",
		"Waking no longer floods the notifications with old news.",
		"A little banner hangs by the door of the house you sleep in.",
		"A broken-up ford shows as open water straight away.",
	]},
	{"version": "0.72", "name": "Home Ground", "date": "2026-12-05", "bullets": [
		"Each village's ground is edged on the map and shaded on the land map, and it grows as they build. The Realm lists what you've heard of each village. Ruins are named on the land map up close.",
		"A stone watchtower sees further and warns sooner, and a timber tower can be raised to stone. Break up a ford's rocks and you can bridge it.",
		"Elders fight on, slower with each year past sixty. Housemates come when one of you fights a beast at home. Ask anyone, even asleep in a raid, to join your band. Bands camp well away from villages.",
		"Accepted help gets a flag on both maps. Petitions are answered from Talk. A plea whose need has passed lapses on its own.",
		"Milk and lone meat get used before they turn. Standing torches are kept lit after dark. A full pack piles the rest where you work and carries on.",
		"Smoother on the phone. Take all on a store or pile. Zoom is a small icon at the top, Realm sits over Pack, and a button waiting for a second tap glows blue.",
	]},
	{"version": "0.71", "name": "What It's Worth", "date": "2026-12-04", "bullets": [
		"Prices follow need: a full larder pays less for each one more, food on the turn barely sells, and a plan they already have is worth little. People pay more for what they're short of: a food they haven't had, stone for the house they're raising, feed for hungry animals. The trade sheet says why.",
		"The practice games grow more involved as you get better at a skill: longer signs, more to watch for, things to leave alone.",
	]},
	{"version": "0.70", "name": "Plough and Pasture", "date": "2026-12-04", "bullets": [
		"Grow oats, rye, cabbage, onions, and carrots, with rice in a paddy by the water. Each has its own season and keeping. Cook oat porridge, rye bread, and pottage.",
		"Fields tire under the same crop year on year. Rest them, change what you sow, or spread manure to bring the ground back. Villagers rotate their fields too.",
		"Keep cows for milk, butter, and cheese that lasts the winter, and tan their hides into leather. Pigs forage in the woods, eat scraps, and breed fast. Pens fill with muck to clear.",
		"Wild cows and pigs roam with the feral goats. Herds sleep at night, huddle in the cold, and stand together when wolves come for them.",
		"A new character chooses the village they start in, from a card for each: its people, food, ways, and dangers. Every village has a couple at its heart, and a village that had none takes one in.",
		"Fights run themselves: time goes on until one is over, and you join your side's fight. Raiders making off with your goods are fought, not chased off, and drop what they took when they fall.",
	]},
	{"version": "0.69", "name": "Bound by Oath", "date": "2026-12-03", "bullets": [
		"Make pacts with other villages: talk to their head to offer your protection, ask for theirs, offer an alliance, or demand a tithe. The Realm in the menu lists every pact you know of, and the map draws them.",
		"A protected village sends its protector a tithe each week, carried by one of its people. Withhold it, squeeze too hard, or break your word, and the pact ends in a grudge. A village pushed too far throws off its protector.",
		"When a band comes for a village with pacts, its protector and allies are called on: send fighters or go yourself. A protected village owes its protector fighters too. Refused, late, or never there is a broken word, and twice ends the pact.",
		"Tower shields keep off arrows and slingstones. Spells can be written onto scrolls and read, and ruins give up scrolls. Bury the dead where they lie, with no marker.",
		"Buttons that can't be undone ask for a second tap. The camera keeps you in the middle of what you can see, Back in the Arena goes back, and an offer waits at the top of Talk.",
		"A trade shows what each side will carry, a forge going out pauses the work, a knife can be a tool or a weapon, and deathcaps grow along the water.",
	]},
	{"version": "0.68", "name": "Written Down", "date": "2026-12-01", "bullets": [
		"You start knowing how to make and build the basics. Everything else is learned: from someone who knows, from a written plan, or by taking a thing apart. Everyone keeps what they already make, and only real teachers get a name for it.",
		"Write plans of what you know with Calligraphy, on hemp paper in berry ink. A plan teaches whoever reads it and is used up. Scribes write and sell them, and traders carry them far.",
		"Grow hemp, soak it, beat it to pulp, and form paper; twist rope from reeds or hemp. Sow fescue in a pen and it spreads into a hay meadow inside the fence.",
		"Coin rides in a pouch, out of the pack. Empty gear slots show what you could wear, holding a job names the tool that speeds it, notices stack, and cats roam free.",
		"Spells glow at night: firebolts trail embers, mending glows green, enchantments glint. A firebolt costs less warmth, and nerve in a fight is steadier.",
		"In the Arena, set each person's stance (their weapon follows), arm them from the armoury, and read each fight blow by blow. Villagers put armour on when trouble comes. Bands gather out of bow range and charge together.",
	]},
	{"version": "0.67", "name": "Shoulder to Shoulder", "date": "2026-11-30", "bullets": [
		"Set out with a band from Talk: raid a village, take a caravan to trade, hunt, or patrol against a band's camp. Ask anyone to join you, and the keen may come and offer.",
		"When you lead your village out, someone of your household minds it while you're gone and decides as their nature has it. You hear what they did when word reaches you.",
		"Fights keep a formation: shield wall, flank attack, wedge, skirmish, ring, or loose. Leaders choose one to suit their people and the ground, and when you lead you choose your own.",
		"In a fight you pick your stance and formation and the rest happens by itself: no walking, and if someone else leads you take your place in their line. The fallen show only once the fight is over.",
		"Bands mostly strike by day now, so you can see the fight. The village posts a watch: people stay near home, armed, until it's over.",
		"Hold the minimap to leave a flag with a note. The Arena matches its foes to the side you bring and shows what each person did, and boars are tougher. The menu runs You, your village, The world, and Settings.",
	]},
	{"version": "0.66", "name": "The Practice Yard", "date": "2026-11-30", "bullets": [
		"Menu has the Arena: practice fights with your own people and gear against bandits, a caster's band, wolves, a boar, the restless dead, or copies of yourselves, on open ground, behind a palisade, in woods, at your own home, or on a bridge. Nothing there is real.",
		"In the Arena, sliders set how fast blows come and how fast a charge covers ground. Play the bout or let it run, then see who did what.",
		"Fights last longer: blows and shots come slower, a charge closes the ground fast, and nerve breaks before everyone is dead. Hunting is harder for it.",
		"A palisade is cover: shots from outside miss more, and foes must go round it. Your archers take their places on it.",
		"Once you refuse a band, lead your household out to their camp by day. Beaten or scattered, they won't come that night, and bold village heads do the same.",
		"Stores, the Pack, and Build say it with pictures and numbers, and a Storage tab shows where everything is kept. Do opens on Craft when there's nothing to do here. Armour slows you a little, and beasts killed while you slept show in Fights.",
	]},
	{"version": "0.65", "name": "At a Glance", "date": "2026-11-30", "bullets": [
		"Rows show what you need at a glance: a picture, the time, damage, warmth, armour, and costs, with costs in red and gains in green. Hold any row, greyed or not, for the whole story.",
		"Do has Here, Craft, Cast, and Build, and what you can't do yet folds away under why: no materials, not here, or not known yet.",
		"The Pack splits into Equipped and Carried: unequip a piece to carry it instead, or equip anything you carry.",
		"Every spell has its own picture, the top bar shows one for each need, and a fight clears the screen down to your stance and Flee.",
		"Rest, your character, skills, news, and the need sheets say more with bars and numbers, and fewer words.",
		"Villagers make a handcart and push it for big hauls of stone, poles, firewood, and hay.",
	]},
	{"version": "0.64", "name": "Spells Unwoven", "date": "2026-11-30", "bullets": [
		"Turn a foe's spell as it forms with Unweave, end the spells laid on someone with Dispel, and lay the restless dead back in the ground.",
		"Hold an aura about you in a fight: Bulwark for your side's armour, Steadfast for their nerve, Dread to shake your foes. It costs you every hour you keep it up.",
		"Enchant what you carry: Flame edge, Warding, Warmth-weave, and Tireless, each lasting a month. Some are taught; some are only found written in ruins.",
		"Fish faster with a stone or iron rod, and cats eat cooked and smoked fish too.",
		"Once you refuse a band, you can go out and strike first. A neighbour wanting a hand with a repair says it's mending.",
		"A named cat shows its name on the map, a name box stays above the keyboard, and holding a greyed button says why it's greyed.",
	]},
	{"version": "0.63", "name": "Through the Mail", "date": "2026-11-29", "bullets": [
		"Spells go straight through armour: against a bolt only a ward helps. Armour now counts to five, so a cap, a cloak, a jerkin, and a shield all tell, and the Pack says when you wear more than counts.",
		"Rafts pass under bridges, stop where they run aground, and say what's in the way. Standing in a pitched tent, you show in its doorway, and the night's picture is wherever you sleep, in its season.",
		"Mend someone beside you from the Magic tab. Plans beside you come first in Do, holding Take lets you choose how many, and Talk's tabs stay put when you switch.",
		"Wanderers and bands left starving at the map's edge forage, cook, move on, and find shelter, and a village with room takes in a lone one. A hand you promised counts only when it's yours.",
		"Households keep up with tending their young plantings, share water between the huts, and the hints say where food and water are kept.",
	]},
	{"version": "0.62", "name": "Strike Camp", "date": "2026-11-29", "bullets": [
		"Carry a tent (linen and poles) and pitch it on open ground in twenty minutes. Build a raft at the water's edge and pole it along rivers and meres, up onto the bank and off.",
		"A raiding band fights as one side: no more raiders cutting each other down. The house wakes when you spot raiders, and whoever comes to your side goes for your foe. When your household fights near you, you're in it by your stance: time slows, and Fight joins in.",
		"In a fight, a strip by Menu shows your HP and the needs your spells draw on; at HP 0 a red Strength bar says what's left. The game no longer stalls when a far-off trader sets out.",
		"Talk shows how much each person thinks of you. Need you lists only those you could help. People from elsewhere are named with their village, and three declined lessons and they stop asking.",
		"Trade keeps its verdict in view, and holding + or - moves a whole stack. Trade, the Pack, and piles no longer shift under your thumb; greyed rows and plans say what's missing; a tap on the pad is always a step; Talk keeps its gifts under one row.",
		"Things are worth what goes into them: the quilted jerkin is warmer, with two armour; a wool cloak beats a hide one for warmth; the maul hits harder. Palisades run north-south too, with their own look, and every item has a picture of its own: no more cloaks that look like jerkins.",
	]},
	{"version": "0.61", "name": "Quiet Nights", "date": "2026-11-28", "bullets": [
		"Nights run smoother on the phone, with no stutter in the small hours, and a hearth's light is softer after dark.",
		"Snow above freezing falls as rain. Game that gets away says so, and a hunt names the right drops and weapon. Walking into water says \"Can't go that way\". Build rows say where each building is.",
		"\"Put away where it belongs\" uses only the stores near you. Villagers stitch rabbit pelts into hides, and pens no longer take in more than they hold.",
		"Crafting shows what a thing gives (warmth, armour, damage) and whether it beats what you wear now. Wool mittens have their own picture.",
		"More music: new tracks for the day, the night, and danger.",
		"This list: Menu → Changes, a few lines and a name for every release.",
	]},
	{"version": "0.60", "name": "Day of Prayer", "date": "2026-11-28", "bullets": [
		"Some people are devout, and a village can be given to faith: once a week its faithful gather at the chapel or on the green to pray, and belong among their own.",
		"Build a chapel (no plan needed), keep the day of prayer wherever you live, or pray at a chapel on any other day.",
		"Keep the faith is a new aim in life, and devout a new nature.",
		"Gathering follows skill: a beginner brings home a little, a master a great deal more, and the gains come slowly at the top.",
		"A hunter of great skill sometimes brings back small pelts from small game, to be sewn into hides.",
		"Choose what to wear (Pack): keep a hide cloak on for its armour while you carry finer cloaks to trade.",
	]},
	{"version": "0.59", "name": "A Good Name", "date": "2026-11-28", "bullets": [
		"What you do gets about: heal, build for others, and keep your word, and strangers think well of you before you meet.",
		"Steal, break your word, or cast where magic is hated, and strangers shun you: no talk, no trade, the door shut.",
		"A name fades over a year or two unless you keep at it. The Character sheet says what people say of you, and where.",
		"Offer yourself to a village as healer, hunter, builder, smith, or caster, paid mostly in regard. The sick who have heard of a healer come to ask.",
		"Names on the map no longer run into each other.",
	]},
	{"version": "0.58", "name": "Staff and Shelf", "date": "2026-11-27", "bullets": [
		"Staves and idols: made only by someone who has read how, imbued for one spell, they make that spell cheaper to cast, and may crack.",
		"Bows, staves, the pike, the greatsword, and the maul take both hands, so no shield beside them. Your stance leans which weapon you take up.",
		"Tending the land is a spell now, for anyone who knows magic, with a cost of a little of everything.",
		"Everything in its place: craft stores keep their own craft's things, and the new stone armoury keeps weapons, armour, and shields.",
		"Nights pass smoother at a busy home.",
	]},
	{"version": "0.57", "name": "Field and Pen", "date": "2026-11-27", "bullets": [
		"A fight's screen is the fight: only what you need to fight shows while one is on.",
		"Sowing, tending, and harvesting go to the field you stand on, and a drop over a field or a young tree shows when it wants tending.",
		"Animals can be led to a new pen, and a pen has room for so many: a crowded one finds too little grass.",
		"Raw meat must be cooked or dried before it is eaten, by you and by villagers.",
		"A busy home with many animals runs smoother.",
	]},
	{"version": "0.56", "name": "Twelve Villages", "date": "2026-11-27", "bullets": [
		"The land is four times the size, with about a dozen villages, each of its own kind, and hills, meres, and rivers between.",
		"An older world keeps its land and gains the new country round it.",
		"Ask a trader, or anyone from far away, to stay and live with you; the further their home, the harder it is to keep them.",
		"A partnership too long apart cools and fades, and you can let one go yourself.",
		"One blow a strike: the magic stance no longer shoots and casts in the same breath.",
	]},
	{"version": "0.55", "name": "Room to Grow", "date": "2026-11-26", "bullets": [
		"The game runs quicker with many more villagers and a bigger map, ready for the country to grow.",
		"Getting hardened to hunger, thirst, tiredness, or cold counts the hours of the whole day.",
		"Pick stone from rubble, for half what a quarry gives. Small game is hunted only in standing woods.",
		"Animals caught mid-step hold still while time stands still.",
	]},
	{"version": "0.54", "name": "Wool and Ways", "date": "2026-11-23", "bullets": [
		"Sheep, flax, the drop spindle, and the loom: spin, weave, and sew your own wool and linen clothes.",
		"Every village has its ways (farming, trade, war, magic, care, stone and iron, the woods), from who heads it and who lives there. Head one and say what it is about.",
		"Take a sapling from a living tree or a cutting from a berry bush and plant it; young plantings want tending through their first year.",
		"Aim counts: a beginner misses more, with bow and bolt alike. Your nature grows from what you do, and tools come in stone and iron.",
	]},
	{"version": "0.53", "name": "Desire Lines", "date": "2026-11-22", "bullets": [
		"Lay earth and stone paths: quicker to walk, and they join the roads.",
		"Feet wear paths of their own where people walk the same way day after day.",
		"News shows only what is new to you.",
		"A building whose plan you don't know offers Study, or says what you still need.",
		"Tapping the same button again and again no longer slides the sheet under your finger.",
	]},
	{"version": "0.52", "name": "Drill and Depart", "date": "2026-11-22", "bullets": [
		"The training yard and the archery butts: drill melee or ranged without blood, once you have learned their plans.",
		"A lesson in melee at a yard, or ranged at the butts, counts for more.",
		"Crowded villages thin out: groups leave for the city or go to found a village of their own, families and partners together.",
	]},
	{"version": "0.51", "name": "Name the Place", "date": "2026-11-22", "bullets": [
		"Your home is a village like the others, with a name of its own, and anyone who lives there can rename it.",
		"Home is wherever you live: move in elsewhere and that village's chore board and people are yours.",
		"A new world starts with setting it up and making your character, and shows a bar while it is made.",
		"Buttons that open another page are pale with a › at the end. Zoom has two steps, near and far.",
	]},
	{"version": "0.50", "name": "More Teeth", "date": "2026-11-21", "bullets": [
		"Magic wears on the land it is cast on: lean on it too hard and crops sour, animals sicken, and at worst the dead walk. Tend the land or raise standing stones to mend it.",
		"Sickness spreads from person to person, and a hard year can empty a village.",
		"Trouble keeps pace with how well you are doing, and some bands bear a grudge.",
		"See at a glance who needs healing or help.",
		"A hurt boar charges whoever hurt it, so hunting has teeth. And you can start a fight with a person.",
	]},
	{"version": "0.49", "name": "Knock First", "date": "2026-11-20", "bullets": [
		"You can't walk into someone else's hut or sleep in it unless they let you. Ask \"Could I stay the night?\"",
		"Hold or tap a hut to see whether it is open to you, and why.",
		"Smoother on the phone, even with sixty villagers about.",
		"Far villages live on in a lighter way, so the land can hold many more people.",
	]},
	{"version": "0.48", "name": "Feral", "date": "2026-11-20", "bullets": [
		"Wild goats and hens roam the land: lure them with their feed and tame them.",
		"More life about: rabbits, ducks, butterflies, and crows.",
		"A village's burial ground stays outside the village instead of creeping into it.",
	]},
	{"version": "0.47", "name": "Wear and Tear", "date": "2026-11-20", "bullets": [
		"Buildings wear out over the years and want mending now and then; left alone, they fall to ruin.",
		"Walking about with many villagers is smoother, and letting go of the pad no longer stalls while the game saves.",
		"A village with no room for another field no longer freezes the game looking for one.",
	]},
	{"version": "0.46", "name": "Raise the Roof", "date": "2026-11-19", "bullets": [
		"Raise a building to its better kind where it stands: a hut to a stone house, a lean-to to a hut, a grave marker to a headstone.",
		"Nobody is born knowing the forge: learn its plan from a smith, a written plan, or by study.",
		"Skipping ahead is about a third quicker, and the years come out the same.",
		"The menu fits on one screen.",
	]},
	{"version": "0.45", "name": "Faces in the Crowd", "date": "2026-11-18", "bullets": [
		"Villagers look like themselves: skin, face, hair, and clothes of their own, a hat now and then, grey hair with age.",
		"Someone coming into view no longer flickers at the edge of sight.",
		"A friend calls on you at home, from within a good day's walk.",
		"Raiders near the store are met at once, and anyone who sides with them draws your household in.",
	]},
	{"version": "0.44", "name": "Over the Water", "date": "2026-11-18", "bullets": [
		"Bridges: a timber bridge or a stone arch carries you over a stream, raised a section at a time from the bank.",
		"Villagers and bands fight together: some wait for a friend, some stand in front of the most exposed.",
		"A club's blow dazes far less often.",
	]},
	{"version": "0.43", "name": "A Tidier Table", "date": "2026-11-18", "bullets": [
		"Do's tabs are tidier: each row a picture and a title, its card a hold away, what can't be done after what can.",
		"Tap a thing's name in the pack or a store for its card. Gifts and asks have pictures too.",
		"Menu → Fights: every fight, who did what.",
		"Ruins are a hut's size with broken walls round a floor you can stand on and search.",
	]},
	{"version": "0.42", "name": "The Shape of Things", "date": "2026-11-17", "bullets": [
		"Spells grow from spells: frost shard and far sight from glimmer, stone fist from hearthglow, quicken, calm, and thunderbolt from others.",
		"Quicken hurries a field, calm turns wolves away and gentles an animal, far sight fills in the map.",
		"Every weapon has a shape of its own: a spear's reach, an axe's swing, a sling's range.",
		"\"Close\" is the word for leaving every screen.",
	]},
	{"version": "0.41", "name": "Each to Their Own", "date": "2026-11-16", "bullets": [
		"Villagers choose how to fight from their build, their work, and their nature, and say no to a stance that isn't them.",
		"Everyone has a personality: two traits (bold, steady, caring, curious, ambitious, timid) that shape how they fight and what they live for.",
		"Arming comes first in wolf season.",
		"The map you have explored is kept as you last saw it.",
	]},
	{"version": "0.40", "name": "Over the Next Hill", "date": "2026-11-16", "bullets": [
		"The map shows only what your household has seen, and fills in as you walk.",
		"Seven sites stand in the wilds, holding plans for new buildings and more, with danger in the deeper ones.",
		"People tell of the sites near them: one you have heard of is a ? on the map until you find it.",
		"Every new building has a look of its own.",
	]},
	{"version": "0.39", "name": "Trouble and Fortune", "date": "2026-11-16", "bullets": [
		"A comfortable village draws trouble every week or two: bands demanding goods, reeves asking dues, the hungry begging, a fugitive at the door.",
		"Word comes first, then a petition to answer from the menu. Letting it lapse is a refusal.",
		"A fever can break on its own if the sick are kept abed, warm, and fed.",
		"Sheets show things as pictures to tap: what someone wears and holds.",
	]},
	{"version": "0.38", "name": "Word Gets Around", "date": "2026-11-16", "bullets": [
		"News travels with people and passes on when they talk. Ask anyone what's new.",
		"Menu → News keeps all you've heard, with a Prices tab for what things cost where.",
		"Word of trouble has a household arm itself; word of hard times makes food dearer.",
		"Tap a hut for its chore board: what wants doing, when, and who did it last.",
		"Hens hatch chicks from eggs set in a nest, and animals cost what they're worth.",
	]},
	{"version": "0.37", "name": "Looking Ahead", "date": "2026-11-15", "bullets": [
		"Households look ahead: food, firewood, and water laid by for winter, fields and houses planned, spears made before the wolves.",
		"Housemates no longer spend all day feeding a campfire.",
		"Things go into whichever store at home has room, and a lit hut lights its yard.",
		"Standing torches: plant one, and a log keeps it lit for twenty hours.",
	]},
	{"version": "0.36", "name": "Stone and Cart", "date": "2026-11-15", "bullets": [
		"Skills go to 100, each level past 20 counting for a little less.",
		"Building plans: the stone house and the well must be learned, studied, read, or bought first.",
		"A quarried rock becomes rubble you can cross, slowly.",
		"Make a handcart and carry four times as much, as traders do.",
	]},
	{"version": "0.35", "name": "Home Before Dark", "date": "2026-11-15", "bullets": [
		"After dark in wolf season nobody leaves home on an errand.",
		"The sick sleep when tired and still get up to eat.",
		"A wolf driven off leaves for good. Hens eat barley seed when there's no barley.",
		"Hungry and Thirsty start sooner, so the words mean something.",
	]},
	{"version": "0.34", "name": "Old Stones", "date": "2026-11-15", "bullets": [
		"Ruins lie in the wilds, far from the villages: search one for old coin, something finely made, a spell in faded writing, or trouble.",
		"Experiment with magic is one button: what you lack steers the spell you reach for.",
		"People is now Talk.",
	]},
	{"version": "0.33", "name": "Quicker Centuries", "date": "2026-11-15", "bullets": [
		"Skipping a hundred years is about two and a half times faster.",
		"Craft from your own store when you stand at it; what won't fit in your pack goes on the shelf.",
		"Sleep is now Rest, Craft is a tab of Do, and Talk lists everyone in sight.",
		"A child is born only where there's a bed free.",
	]},
	{"version": "0.32", "name": "Turn of the Year", "date": "2026-11-15", "bullets": [
		"The seasons show on the land: autumn woods turn gold and red, winter lays snow on everything, spring blossoms.",
		"Elves, dwarves, and orcs.",
		"The upper needs: safety, esteem, and purpose. Choose an aim in life on the Character sheet.",
		"Rest offers relax an hour, nap two hours, or sleep till rested. Arrows on the need bars show which way each is going.",
	]},
	{"version": "0.31", "name": "Lives of Their Own", "date": "2026-11-15", "bullets": [
		"Villagers befriend, partner, and teach each other, have children, grow old, and come home, as you play.",
		"Ask a friend who thinks the world of you to be your partner, or anyone for something to eat when you're hungry.",
		"Weather: rain, storms, snow, and summer droughts.",
		"Attributes grow with use and wane with age. Gear comes out plain, good, or fine.",
		"Win over a stray dog with food and it follows you and stands with you in a fight.",
	]},
	{"version": "0.30", "name": "Fair Wages", "date": "2026-11-14", "bullets": [
		"The practice games are drawn as what they are: rune stones, the forge, the pot, a furrow, a goat to milk.",
		"A teacher who thinks well of you gives more in a round.",
		"Wages are paid in what the worker needs most, and the well-fed who dislike you won't take a task.",
		"A far place remembers how its trader was met.",
	]},
	{"version": "0.29", "name": "Winter Bites", "date": "2026-11-14", "bullets": [
		"Winter is colder and the cold bites faster: the woodpile matters.",
		"Fish leap where there are fish; bushes are bare in winter.",
		"Menu → Character: your attributes and what each does.",
		"A company is founded by asking a friend, and Social grows by chatting, favours, and gifts.",
		"Borders on the sheets follow the seasons.",
	]},
	{"version": "0.28", "name": "Laying By", "date": "2026-11-14", "bullets": [
		"Time slows only while you're actually fighting, not whenever a wolf is near.",
		"Villagers dry fish, meat, berries, and mushrooms on a rack before they spoil.",
		"Menu → Almanac: a picture and a page for everything you've come across.",
		"Ask someone from elsewhere to come and live with you.",
	]},
	{"version": "0.27", "name": "Read the Label", "date": "2026-11-14", "bullets": [
		"A Recipes tab: everything that can be made, gathered, grown, or built, what it takes and where.",
		"Hold a thing's name, or a button with more to say, to read about it.",
		"Work, building, a lesson, or a chat starts the moment you choose it.",
		"A lesson waits while you work at something else.",
	]},
	{"version": "0.26", "name": "Every Trade a Game", "date": "2026-11-14", "bullets": [
		"A practice game for every skill but social while someone teaches you: strike while it's hot, cut to the mark, sow the row, milk in time.",
		"The wolf, the deer, the goat, and the hen are redrawn to match the people.",
	]},
	{"version": "0.25", "name": "Practice Makes", "date": "2026-11-14", "bullets": [
		"While someone teaches you magic or construction, a Practise button appears: trace the signs, or raise a wall beam by beam.",
		"A good round counts for up to two hours of the lesson at once.",
		"Traders have a handcart, and a refused trade says why.",
	]},
	{"version": "0.24", "name": "New Faces", "date": "2026-11-14", "bullets": [
		"New people, a new you, and a new menu.",
		"Catch fish wherever there's water, then cook or dry them.",
		"Placing a building takes two taps: one to see it, one to plan it.",
		"Pack has tabs beside a store, and a store says how many days of food it holds.",
		"Villages with plenty send food to ones going short.",
	]},
	{"version": "0.23", "name": "Small Mercies", "date": "2026-11-14", "bullets": [
		"Eat and Drink say what and from where.",
		"A lesson counts for more if you practise the skill while you're taught.",
		"Help has a search box, and sleepers have z's.",
		"Hold a built thing to take it down for half its materials. Eggs can be cooked.",
	]},
	{"version": "0.22", "name": "Not Yours", "date": "2026-11-13", "bullets": [
		"Other people's stores are theirs: taking from one is a Steal, asked twice.",
		"Seen, they think far less of you; unseen, they find it gone and suspect whoever was about.",
		"Eat and Drink never touch someone else's store.",
	]},
	{"version": "0.21", "name": "Something to Sow", "date": "2026-11-13", "bullets": [
		"An older world gains the seed a new one starts with, at home and in Brackenford.",
		"Brackenford has two fields of its own.",
		"A harvest gives back more seed than it took.",
	]},
	{"version": "0.20", "name": "Many Hands", "date": "2026-11-13", "bullets": [
		"Work a neighbour's field: the harvest goes to their store, and the household thinks the better of you.",
		"Hand someone what they're short of for the thing they're making.",
		"Neighbours do kindnesses for each other while you're away.",
	]},
	{"version": "0.19", "name": "Hungry Strangers", "date": "2026-11-13", "bullets": [
		"A far place that goes hungry long enough sends a band up its road, to camp near the gate.",
		"Feed them, and a company's leader may bring them in to settle.",
		"Leave them, and watch your store.",
	]},
	{"version": "0.18", "name": "The Roads Join", "date": "2026-11-13", "bullets": [
		"A track runs south from your village, and the road runs on east from Brackenford to Eastmere.",
		"Messages sit on their own parchment.",
		"Eggs, hay, seeds, logs, poles, thatch, milk, and hides have icons of their own.",
	]},
	{"version": "0.17", "name": "Kindness Returned", "date": "2026-11-13", "bullets": [
		"Neighbours feed someone weak from hunger.",
		"Friends from elsewhere call with a present and news.",
		"Carry materials to a neighbour's building plan.",
	]},
	{"version": "0.16", "name": "Wider Country", "date": "2026-11-13", "bullets": [
		"The land is bigger: Eastmere, a weavers' village on a mere, and deep forest to the south.",
		"Traders come up the roads from beyond the map.",
		"Do is what the spot offers; Craft is what you make from the pack.",
		"Sheets scroll from anywhere, and the map has small life in it: smoke, glints on water.",
	]},
	{"version": "0.15", "name": "Leave It There", "date": "2026-11-13", "bullets": [
		"Drop things where you stand.",
		"A plan takes materials from your pack and from anything beside it, so big builds can be done in trips.",
		"Tap the pad's middle for a map of the land.",
	]},
	{"version": "0.14", "name": "Birdsong", "date": "2026-11-13", "bullets": [
		"Music: a title theme, calm by day, sparser at night, tense when a wolf is near.",
		"Birdsong, crickets, the fire's crackle, footsteps.",
		"Music and Effects each switch off from the menu.",
	]},
	{"version": "0.13", "name": "A Fresh Coat", "date": "2026-11-13", "bullets": [
		"A new look: a title screen, the map drawn from tile sheets, icons in the pack.",
		"Menu → Credits: whose work this is.",
		"Hold a penned animal to see what it is.",
	]},
	{"version": "0.12", "name": "Company Kept", "date": "2026-11-13", "bullets": [
		"Found a company with a friend beside you.",
		"Smithing, ore in the hills, and the forge at Brackenford.",
		"Glimmer, and a dark art taught only to the trusted.",
		"Hold a tile to look at it from afar, or a person to call them over. Make torches and light one at dusk.",
		"A hungry month hardens you to hunger. Menu → Skills, and Help.",
	]},
	{"version": "0.11", "name": "Fair Trade", "date": "2026-11-12", "bullets": [
		"Trade by barter: what a thing is worth depends on what they need.",
		"Buy a goat or a hen, dig a pen, and keep them.",
		"Chills, fevers, and gripes: get warm and ask for treatment in time.",
		"Hold Store or Take to choose how many.",
	]},
	{"version": "0.10", "name": "Seed, Spell, and Raid", "date": "2026-11-12", "bullets": [
		"Dig a field, sow barley in spring, tend it, and bring in the harvest.",
		"Magic: befriend the hermit in the northern woods and learn a spell or two.",
		"The desperate raid by night: someone awake by the store is enough to turn them back.",
	]},
	{"version": "0.9", "name": "Teeth", "date": "2026-11-12", "bullets": [
		"Wolves come in autumn and winter: fight, flee, or be ready.",
		"Make a reed cape or a hide cloak, a club, a spear, or a sling.",
		"Choose a stance before a fight: how you fight, and with what.",
		"Wounds and injuries, treated in time by someone who knows medicine.",
	]},
	{"version": "0.8", "name": "The Line Goes On", "date": "2026-11-12", "bullets": [
		"When you die, carry on as someone else: one of your line, or a newcomer.",
		"Skip a hundred years and see what became of the land.",
		"Firelight at night, and a bar for work under way.",
		"Tap a need to see what's affecting it. Sheets touch-scroll.",
	]},
	{"version": "0.7", "name": "Hearth and Home", "date": "2026-11-10", "bullets": [
		"Huts have a hearth: a winter night needs walls, clothes, and a fire.",
		"Lay by food and firewood for winter, or don't see spring.",
		"Walk by hand with the d-pad.",
		"Obituaries, your story, and your village's history.",
	]},
	{"version": "0.6", "name": "While You Were Away", "date": "2026-11-10", "bullets": [
		"Your village lives on while you're away, and catches up when you come back.",
		"Coming home after a while, you hear what happened while you were gone.",
		"A stranger sometimes passes through Brackenford, and may settle.",
		"Villagers take work from an employer, and get paid, or don't.",
	]},
	{"version": "0.5", "name": "Neighbours", "date": "2026-11-10", "bullets": [
		"Housemates at home, and folk in Brackenford, each living their own day.",
		"Chat, ask for help, ask to be taught, or take paid work.",
		"People keep their word, or break it, by how they think of you.",
		"Low spirits can break anyone for a while.",
	]},
	{"version": "0.4", "name": "Sticks and Stones", "date": "2026-11-10", "bullets": [
		"Gather, chop firewood, draw water, cook, and dry food.",
		"Food spoils, faster when warm or damp.",
		"Plan a building and raise it with your own hands.",
		"Fires burn their fuel and go out.",
	]},
	{"version": "0.3", "name": "Hungry and Cold", "date": "2026-11-09", "bullets": [
		"Food, water, rest, warmth, and belonging: let them slip and you weaken, then die.",
		"The weather turns with the seasons; clothes, a roof, and a fire keep you warm.",
		"Eat, drink, and sleep until rested.",
	]},
	{"version": "0.2", "name": "First Steps", "date": "2026-11-09", "bullets": [
		"A village in the woods, a stream, and the road to Brackenford.",
		"Time runs only while you hold it.",
		"Day and night, and sleep to pass the dark.",
	]},
]


## "0.61" from "0.61.0" (or "0.61").
static func minor_of(version: String) -> String:
	var parts := version.split(".")
	return "%s.%s" % [parts[0], parts[1]] if parts.size() >= 2 else version


## The entry that tells of the running version: its own if it has one (a named patch, "0.79.1"),
## else its minor's ("0.79"). "" for none.
static func entry_for(running: String) -> String:
	for r in RELEASES:
		var v := String(r.version)
		if minor_of(v) == minor_of(running) and compare_full(v, running) <= 0:
			return v
	return ""


## -1, 0 or 1 as `a` is older than, the same as or newer than `b`, patch and all ("0.79" is 0.79.0).
static func compare_full(a: String, b: String) -> int:
	var x := a.split(".")
	var y := b.split(".")
	for i in 3:
		var p := int(x[i]) if i < x.size() else 0
		var q := int(y[i]) if i < y.size() else 0
		if p != q:
			return -1 if p < q else 1
	return 0


## -1, 0 or 1 as major.minor `a` is older than, the same as or newer than `b`.
static func compare(a: String, b: String) -> int:
	var x := minor_of(a).split(".")
	var y := minor_of(b).split(".")
	for i in 2:
		var p := int(x[i]) if i < x.size() else 0
		var q := int(y[i]) if i < y.size() else 0
		if p != q:
			return -1 if p < q else 1
	return 0


## "28 November 2026" from "2026-11-28"; "" stays "".
static func shown_date(iso: String) -> String:
	var p := iso.split("-")
	if p.size() != 3:
		return ""
	const MONTHS := ["January", "February", "March", "April", "May", "June", "July", "August", "September", "October", "November", "December"]
	return "%d %s %s" % [int(p[2]), MONTHS[clampi(int(p[1]) - 1, 0, 11)], p[0]]
