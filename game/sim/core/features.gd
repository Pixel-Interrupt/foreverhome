extends RefCounted
## 0.79 (costs079): a tools-only switch to take a feature away, for tools/feature_costs079.gd's
## ablation (what removing a feature would save, measured, since caches interact). `off` holds the
## names switched off; it is empty in play and in every check, so nothing reads differently then.
## Each name is read at the feature's own entry points (FEATURES lists them and where).
static var off := {}

## Every name the switch knows, and what reads it (for the tool's --list and the report).
const FEATURES := {
	"news": "News.off: word of events, prices and the evening's sharing (the system's own switch)",
	"worship": "Worship.off: the day of prayer, its call and gathering (the system's own switch)",
	"asks": "Asks.off and Services.off: households asking for help, neighbours serving (their own switches)",
	"story bands": "Story.off and Bands.off: petitions, the storyteller's bands, bands' teeth (their own switches)",
	"wild animals": "the wild animals are taken off the map at the start and none spawn (Animals.spawn_tick)",
	"feral herds": "the feral herds are taken off the map at the start, none appear (Feral.day, Feral.hour_herds)",
	"livestock": "every kept animal is taken off the map at the start (the households' herds, flocks and pets)",
	"upper needs": "safety, esteem, purpose and comfort stand still (Needs.tick passes over them)",
	"warmth": "warmth stands still (Needs.tick passes over it: felt temperature, glows, fires near)",
	"think plantings": "the think's plantings, paths and land parts are passed over (AI._choose_part 12-15)",
	"think crafts": "the think's crafts and tools parts are passed over (AI._choose_part 2-3)",
	"think calls": "the think's calls part is passed over (worship, feasts, chores asked, employment, teachers, share)",
	"think aim": "the think's aim part is passed over (life aims, drill, clearing the woods, fords)",
	"household wants": "the household's wants are never worked out (Priorities: no food, fuel, water, building wants)",
	"fellowship": "Fellowship.day does nothing (friendships, partners, lessons)",
	"surplus": "Surplus.reckon finds no household past enough (no taper, no paid lessons, no building up, no trades of the surplus)",
	"fx life": "the map's life (ducks, butterflies, crows, flocks, fireflies) is not drawn",
	"fx weather": "rain and snow are not drawn",
	"fx smoke": "chimney smoke and embers are not drawn",
	"lights": "the fires' lights are left off at night",
	"floaters": "the words over people's heads (what they start, what happens) are not shown",
}
