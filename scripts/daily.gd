class_name Daily
extends RefCounted
## The daily puzzle: one puzzle per calendar date (the player's local date), the same
## for everyone on that date. A new one starts at local midnight.
## Size grows through the week: Mon 6x6 ... Sun 10x10.

## Grid size by weekday, Sunday first (Godot's weekday numbering).
const SIZES_BY_WEEKDAY := [10, 6, 7, 8, 8, 9, 9]
const MONTHS := ["Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"]
const DAYS := ["Sun", "Mon", "Tue", "Wed", "Thu", "Fri", "Sat"]


## Today's local date as "YYYY-MM-DD".
static func today() -> String:
	return Time.get_date_string_from_system()


## The date `days` away from `date` (negative = earlier).
static func shift(date: String, days: int) -> String:
	var unix := Time.get_unix_time_from_datetime_string(date + "T12:00:00")
	return Time.get_date_string_from_unix_time(unix + days * 86400)


static func weekday(date: String) -> int:
	var unix := Time.get_unix_time_from_datetime_string(date + "T12:00:00")
	return int(Time.get_datetime_dict_from_unix_time(unix)["weekday"])


static func size_for(date: String) -> int:
	return SIZES_BY_WEEKDAY[weekday(date)]


## "2026-11-17" -> "Tue, Nov 17"
static func pretty(date: String) -> String:
	var p := date.split("-")
	return "%s, %s %d" % [DAYS[weekday(date)], MONTHS[int(p[1]) - 1], int(p[2])]


static func seed_for(date: String) -> int:
	var p := date.split("-")
	var k := int(p[0]) * 10000 + int(p[1]) * 100 + int(p[2])
	return (k * 2654435761) % 2147483647 + 17


## Builds the puzzle for a date (slow for big grids - run on a thread).
static func generate(date: String) -> Dictionary:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_for(date)
	var n := size_for(date)
	var d := PuzzleGenerator.generate(n, rng)
	if not d.is_empty():
		d["n"] = n
	return d


## Seconds left until local midnight, when the next daily starts.
static func seconds_until_midnight() -> int:
	var t := Time.get_time_dict_from_system()
	return 86400 - (int(t["hour"]) * 3600 + int(t["minute"]) * 60 + int(t["second"]))


## 3725 -> "01:02:05"
static func fmt_countdown(secs: int) -> String:
	secs = maxi(0, secs)
	return "%02d:%02d:%02d" % [secs / 3600, (secs / 60) % 60, secs % 60]


## Streak after finishing the daily for `date`. `state` = {"last", "streak", "best"}.
## Finishing on the day after the last one grows the streak; a gap restarts it at 1;
## finishing the same date again changes nothing.
static func record_completion(state: Dictionary, date: String) -> Dictionary:
	var last: String = state.get("last", "")
	var streak: int = state.get("streak", 0)
	var best: int = state.get("best", 0)
	if last == date:
		return {"last": last, "streak": streak, "best": best}
	streak = streak + 1 if last == shift(date, -1) else 1
	return {"last": date, "streak": streak, "best": maxi(best, streak)}


## The streak to show today: it is still alive if the last daily was today or yesterday.
static func current_streak(state: Dictionary, on_date: String) -> int:
	var last: String = state.get("last", "")
	if last == on_date or last == shift(on_date, -1):
		return int(state.get("streak", 0))
	return 0
