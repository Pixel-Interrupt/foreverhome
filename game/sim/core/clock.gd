extends RefCounted
## Game time is a whole number of game seconds since the world began: day 0 at 00:00,
## the first day of the first season of year 1. Integer, so it is exact in saves and
## the same on every machine. The calendar (season length, season names) is config data.

const MINUTE := 60
const HOUR := 3600
const DAY := 86400


static func day(t: int) -> int:
	return t / DAY


static func hour(t: int) -> int:
	return (t % DAY) / HOUR


static func minute(t: int) -> int:
	return (t % HOUR) / MINUTE


static func year_days(cal: Dictionary) -> int:
	return int(cal.season_days) * cal.seasons.size()


static func year_seconds(cal: Dictionary) -> int:
	return year_days(cal) * DAY


static func year(t: int, cal: Dictionary) -> int:
	return day(t) / year_days(cal) + 1


static func season(t: int, cal: Dictionary) -> String:
	return cal.seasons[(day(t) / int(cal.season_days)) % cal.seasons.size()]


static func day_of_season(t: int, cal: Dictionary) -> int:
	return day(t) % int(cal.season_days) + 1


## "Year 1, spring day 3, 14:05"
static func describe(t: int, cal: Dictionary) -> String:
	return "Year %d, %s day %d, %02d:%02d" % [year(t, cal), season(t, cal), day_of_season(t, cal), hour(t), minute(t)]


## Sunrise and sunset for the season of time t: [hour, hour] (config calendar.daylight).
static func daylight_hours(t: int, cal: Dictionary) -> Array:
	return cal.daylight[season(t, cal)]


## How light it is, 0 (night) to 1 (day), with an hour of twilight centred on sunrise
## and sunset.
static func daylight(t: int, cal: Dictionary) -> float:
	var hours := daylight_hours(t, cal)
	var h := float(t % DAY) / HOUR
	return clampf(h - (hours[0] - 0.5), 0.0, 1.0) * clampf((hours[1] + 0.5) - h, 0.0, 1.0)
