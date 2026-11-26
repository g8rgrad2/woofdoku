class_name Scoring
extends RefCounted
## Score rules.
##   During play: each correct dog = 100, +25 for every correct dog in a row before it
##   (combo, bonus capped at +100). A mistake costs 50 and resets the combo.
##   Revealed dogs give no points. Score never drops below 0.
##   On a win: finish bonus + speed bonus (beat the par time) + no-mistakes bonus.

const DOG_POINTS := 100
const COMBO_STEP := 25
const COMBO_MAX := 100
const MISTAKE_PENALTY := 50


## Points for a correct dog. `combo` counts correct dogs in a row, including this one.
static func dog_points(combo: int) -> int:
	return DOG_POINTS + mini(COMBO_MAX, COMBO_STEP * maxi(0, combo - 1))


## Par time in seconds: finishing faster than this earns a speed bonus.
static func par_seconds(n: int) -> int:
	return n * n * 3


## The end-of-puzzle bonuses plus the total.
static func breakdown(n: int, play_points: int, seconds: float, mistakes: int, helpers: int) -> Dictionary:
	var finish := 50 * n
	var speed := maxi(0, int((par_seconds(n) - seconds) * 4.0))
	var flawless := 40 * n if mistakes == 0 and helpers == 0 else 0
	return {
		"play": play_points,
		"finish": finish,
		"speed": speed,
		"flawless": flawless,
		"total": play_points + finish + speed + flawless,
	}


## 12345 -> "12,345"
static func fmt(value: int) -> String:
	var s := str(absi(value))
	var out := ""
	while s.length() > 3:
		out = "," + s.substr(s.length() - 3) + out
		s = s.substr(0, s.length() - 3)
	return ("-" if value < 0 else "") + s + out
