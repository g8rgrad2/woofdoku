extends Control
## Woofdoku: main menu (with the daily puzzle), level select, level play, daily and practice.

enum Mode { LEVEL, PRACTICE, DAILY }

const PRACTICE_SIZES := [
	{"n": 5, "name": "Puppy (5x5)"},
	{"n": 6, "name": "Good Boy (6x6)"},
	{"n": 7, "name": "Top Dog (7x7)"},
	{"n": 8, "name": "Big Dog (8x8)"},
	{"n": 9, "name": "Pack Leader (9x9)"},
	{"n": 10, "name": "Dog Show (10x10)"},
	{"n": 11, "name": "Best in Show (11x11)"},
]
const SAVE_PATH := "user://woofdoku.cfg"
const START_HINTS := 3     # light bulbs a new player starts with
const START_REVEALS := 3   # dog reveals a new player starts with
const REVEAL_EVERY := 3    # every Nth new level also earns a reveal
const DAILY_REVEAL_STREAK := 7  # every 7th day of a daily streak also earns a reveal
const HELP_TEXT := "Tap: paw mark  ·  Double-tap: dog"

const BG := Color("f7efe8")
const INK := Color("6b4434")
const MUTED := Color("a07d6c")
const CHIP := Color("fbf3ee")
const ACCENT := Color("e07b39")
const ACCENT_DARK := Color("b85d22")
const DONE_GREEN := Color("6fbf73")
const LOCKED_BG := Color("ece3dc")
const DANGER := Color("d64541")

var save := ConfigFile.new()
var save_path := SAVE_PATH  # tests point this at a throwaway file
var bold_font: FontVariation

# Screens
var menu_screen: Control
var select_screen: Control
var play_screen: Control

# Menu
var continue_btn: Button
var menu_progress: Label
var daily_sub: Label
var daily_countdown: Label
var daily_streak_label: Label
var daily_btn: Button
var total_score_label: Label
var _menu_date := ""

# Level select
var select_scroll: ScrollContainer
var select_list: VBoxContainer

# Play
var board: Board
var level_caption: Label
var level_value: Label
var timer_value: Label
var score_value: Label
var diff_value: Label
var dogs_label: Label
var lives: Array = []
var practice_bar: HBoxContainer
var size_select: OptionButton
var status_label: Label
var undo_btn: UIWidgets.RoundButton
var hint_btn: UIWidgets.RoundButton
var reveal_btn: UIWidgets.RoundButton
var play_vb: VBoxContainer
var play_top_spacer: Control
var play_mid_spacer: Control

# Dialogs
var dim: ColorRect
var dialog_holder: CenterContainer
var settings_card: PanelContainer
var settings_restart: Button
var settings_levels: Button
var _practice_data: Dictionary = {}

var mode := Mode.PRACTICE
var current_level := 1
var practice_n := 6
var elapsed := 0.0
var playing := false
var helpers_used := 0
var score := 0          # points earned so far in this puzzle (before end bonuses)
var combo := 0          # correct dogs in a row
var _shown_score := 0.0  # header number counts up towards `score`
var daily_date := ""
var _daily_cache := {}
var _load_token := 0
var _level_cache := {}
var _level_jobs := {}


func _ready() -> void:
	save.load(SAVE_PATH)
	practice_n = int(save.get_value("settings", "size", 6))
	Haptics.enabled = bool(save.get_value("settings", "haptics", true))
	Sfx.enabled = bool(save.get_value("settings", "sound", true))
	add_child(Sfx.new())
	Levels.load_built()
	bold_font = FontVariation.new()
	bold_font.base_font = ThemeDB.fallback_font
	bold_font.variation_embolden = 0.7
	theme = _make_theme()
	var bg := ColorRect.new()
	bg.color = BG
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(bg)
	_build_menu()
	_build_select()
	_build_play()
	_build_dialogs()
	show_menu()


func _exit_tree() -> void:
	for t in _level_jobs.values():
		(t as Thread).wait_to_finish()
	if settings_card and not settings_card.is_inside_tree():
		settings_card.free()


func _process(delta: float) -> void:
	if playing:
		elapsed += delta
		timer_value.text = _fmt_time(elapsed)
	if play_screen and play_screen.visible:
		_fit_board()  # text wrapping can change heights without resizing the screen
		if absf(_shown_score - score) > 0.5:
			_shown_score = move_toward(_shown_score, score, maxf(60.0, absf(score - _shown_score) * 6.0) * delta)
			score_value.text = Scoring.fmt(int(round(_shown_score)))
	if menu_screen and menu_screen.visible:
		_update_daily_card()


func _unhandled_input(event: InputEvent) -> void:
	var k := event as InputEventKey
	if k == null or not k.pressed or k.echo or not play_screen.visible:
		return
	if k.keycode == KEY_Z and k.ctrl_pressed:
		_on_undo()
	elif k.keycode == KEY_H:
		_on_hint()
	elif k.keycode == KEY_N and mode == Mode.PRACTICE:
		new_practice_puzzle()
	elif k.keycode == KEY_ESCAPE:
		_on_back()


func _notification(what: int) -> void:
	# Android back button / gesture.
	if what == NOTIFICATION_WM_GO_BACK_REQUEST:
		if dim and dim.visible:
			_close_dialog()
		elif play_screen and play_screen.visible:
			_on_back()
		elif select_screen and select_screen.visible:
			show_menu()


# --- Progress ------------------------------------------------------------------------------

func highest_completed() -> int:
	return int(save.get_value("progress", "highest", 0))


func is_completed(level: int) -> bool:
	return save.has_section_key("level_times", str(level))


func next_level() -> int:
	return highest_completed() + 1


func _save() -> void:
	save.save(save_path)


static func difficulty_for(n: int) -> String:
	if n <= 5:
		return "Easy"
	if n <= 7:
		return "Medium"
	if n <= 9:
		return "Hard"
	return "Expert"


# --- Screen switching ------------------------------------------------------------------------

func _show_only(screen: Control) -> void:
	_load_token += 1
	playing = false
	_close_dialog()
	for s in [menu_screen, select_screen, play_screen]:
		s.visible = s == screen


func show_menu() -> void:
	_show_only(menu_screen)
	continue_btn.text = "Play Level %d" % next_level()
	var done := highest_completed()
	menu_progress.text = "No levels finished yet - let's go!" if done == 0 \
			else "Levels finished: %d" % done
	total_score_label.text = "Total score  " + Scoring.fmt(total_score())
	_menu_date = ""
	_update_daily_card()


## Sum of your best score on every level and every daily.
func total_score() -> int:
	var total := 0
	for section in ["level_scores", "daily_scores"]:
		if save.has_section(section):
			for key in save.get_section_keys(section):
				total += int(save.get_value(section, key, 0))
	return total


func daily_state() -> Dictionary:
	return {
		"last": str(save.get_value("daily", "last", "")),
		"streak": int(save.get_value("daily", "streak", 0)),
		"best": int(save.get_value("daily", "best", 0)),
	}


func daily_done(date: String) -> bool:
	return save.has_section_key("daily_scores", date)


## Refreshes the daily card: date, size, countdown, streak and button.
func _update_daily_card() -> void:
	var today := Daily.today()
	var secs := Daily.seconds_until_midnight()
	var done := daily_done(today)
	if done:
		daily_countdown.text = "Done!  Next puzzle in " + Daily.fmt_countdown(secs)
	else:
		daily_countdown.text = "Time left  " + Daily.fmt_countdown(secs)
	if today == _menu_date:
		return
	# Date changed (or first draw): refresh the rest.
	_menu_date = today
	var n := Daily.size_for(today)
	daily_sub.text = "%s  ·  %dx%d  ·  %s" % [Daily.pretty(today), n, n, difficulty_for(n)]
	var state := daily_state()
	var streak := Daily.current_streak(state, today)
	daily_streak_label.text = "%d-day streak" % streak if streak > 0 else "Start a streak today!"
	if state["best"] > 1:
		daily_streak_label.text += "   (best %d)" % state["best"]
	daily_btn.text = "Play Again" if done else "Play Daily"
	_tint_button(daily_btn, DONE_GREEN if done else ACCENT, Color.WHITE)


func show_level_select() -> void:
	_show_only(select_screen)
	_populate_level_select()


func _on_back() -> void:
	if mode == Mode.LEVEL:
		show_level_select()
	else:
		show_menu()


func start_level(level: int) -> void:
	_show_only(play_screen)
	mode = Mode.LEVEL
	current_level = level
	practice_bar.visible = false
	undo_btn.visible = false  # no undo in levels; practice mode keeps it
	_fit_board.call_deferred()
	var n := Levels.size_for(level)
	level_caption.text = "Level"
	level_value.text = str(level)
	diff_value.text = difficulty_for(n)
	_begin_loading()
	var token := _load_token
	var data: Dictionary = await _fetch_level(level)
	if token != _load_token:
		return
	if data.is_empty():
		_toast("Couldn't fetch this level - try again!")
		return
	_start_board(data["n"], data)
	# Get the next endless level ready in the background while this one is played.
	if level + 1 > Levels.built_count():
		_fetch_level(level + 1)


func start_daily() -> void:
	_show_only(play_screen)
	mode = Mode.DAILY
	daily_date = Daily.today()
	practice_bar.visible = false
	undo_btn.visible = false
	_fit_board.call_deferred()
	var n := Daily.size_for(daily_date)
	level_caption.text = "Daily"
	var p := daily_date.split("-")
	level_value.text = "%s %d" % [Daily.MONTHS[int(p[1]) - 1], int(p[2])]
	diff_value.text = difficulty_for(n)
	_begin_loading()
	var token := _load_token
	var date := daily_date
	if not _daily_cache.has(date):
		_daily_cache[date] = await _run_threaded(func(): return Daily.generate(date))
	if token != _load_token:
		return
	var data: Dictionary = _daily_cache[date]
	if data.is_empty():
		_toast("Couldn't fetch today's puzzle - try again!")
		return
	_start_board(n, data)


func start_practice() -> void:
	_show_only(play_screen)
	mode = Mode.PRACTICE
	practice_bar.visible = true
	undo_btn.visible = true
	_fit_board.call_deferred()
	level_caption.text = "Practice"
	new_practice_puzzle()


func new_practice_puzzle() -> void:
	_load_token += 1
	_close_dialog()
	playing = false
	var n := practice_n
	level_value.text = "%dx%d" % [n, n]
	diff_value.text = difficulty_for(n)
	_begin_loading()
	var token := _load_token
	var data: Dictionary = await _run_threaded(func(): return PuzzleGenerator.generate(n))
	if token != _load_token:
		return
	if data.is_empty():
		_toast("Couldn't make a puzzle - try again!")
		return
	_practice_data = data
	_start_board(n, data)


func retry_puzzle() -> void:
	if mode == Mode.LEVEL:
		start_level(current_level)
	elif mode == Mode.DAILY:
		start_daily()
	elif not _practice_data.is_empty():
		_load_token += 1
		_close_dialog()
		_start_board(practice_n, _practice_data)


func _begin_loading() -> void:
	board.setup(0, [], [])
	timer_value.text = "0:00"
	dogs_label.text = "-"
	_reset_score()
	_toast("Fetching a fresh puzzle...")
	_update_lives()


func _reset_score() -> void:
	score = 0
	combo = 0
	_shown_score = 0.0
	score_value.text = "0"


func _start_board(n: int, data: Dictionary) -> void:
	board.setup(n, data["regions"], data["solution"], data.get("givens", []))
	elapsed = 0.0
	helpers_used = 0
	_reset_score()
	_update_item_badges()
	playing = true
	_toast(HELP_TEXT)


# --- Puzzle loading (threaded) ------------------------------------------------------------------

func _run_threaded(job: Callable) -> Variant:
	var t := Thread.new()
	t.start(job)
	while t.is_alive():
		await get_tree().process_frame
	return t.wait_to_finish()


func _fetch_level(level: int) -> Dictionary:
	var built := Levels.get_built(level)
	if not built.is_empty():
		return built
	if _level_cache.has(level):
		return _level_cache[level]
	if not _level_jobs.has(level):
		var t := Thread.new()
		t.start(func(): return Levels.generate_level(level))
		_level_jobs[level] = t
	var job: Thread = _level_jobs[level]
	while job.is_alive():
		await get_tree().process_frame
	if _level_jobs.has(level):
		_level_cache[level] = job.wait_to_finish()
		_level_jobs.erase(level)
	return _level_cache.get(level, {})


# --- Play events --------------------------------------------------------------------------------

func _on_board_changed() -> void:
	if board.n == 0:
		undo_btn.disabled = true
		undo_btn.queue_redraw()
		return
	dogs_label.text = "%d/%d" % [board.dog_count(), board.n]
	undo_btn.disabled = not board.can_undo()
	undo_btn.queue_redraw()
	_update_lives()


func _update_lives() -> void:
	for k in lives.size():
		(lives[k] as UIWidgets.IconView).faded = k >= Board.MAX_MISTAKES - board.mistakes


func _on_dog_found(cell: int, by_player: bool) -> void:
	if not by_player:
		return  # revealed dogs give no points (and don't break the combo)
	combo += 1
	var pts := Scoring.dog_points(combo)
	score += pts
	board.add_floater(cell, "+%d" % pts, DONE_GREEN.darkened(0.2))


func _on_mistake(count: int, cell: int) -> void:
	_update_lives()
	combo = 0
	var lost := mini(score, Scoring.MISTAKE_PENALTY)
	score -= lost
	if lost > 0:
		board.add_floater(cell, "-%d" % lost, DANGER)
	var left := Board.MAX_MISTAKES - count
	if left > 0:
		_toast("Ruff! No dog belongs there. %d bone%s left." % [left, "" if left == 1 else "s"], true)


func _on_failed() -> void:
	playing = false
	undo_btn.disabled = true
	_toast("Out of bones - the dogs went home.", true)
	var token := _load_token
	await get_tree().create_timer(0.9).timeout
	if token != _load_token:
		return
	var buttons := [["Try Again", retry_puzzle, true]]
	if mode == Mode.PRACTICE:
		buttons.append(["New Puzzle", new_practice_puzzle, false])
	elif mode == Mode.DAILY:
		buttons.append(["Menu", show_menu, false])
	else:
		buttons.append(["Levels", show_level_select, false])
	_show_result("Out of bones!",
			"That's %d wrong spots - the dogs got confused\nand wandered off. Give it another go!" % Board.MAX_MISTAKES,
			buttons)


func _on_solved() -> void:
	playing = false
	undo_btn.disabled = true
	var n := board.n
	var result := Scoring.breakdown(n, score, elapsed, board.mistakes, helpers_used)
	var final_score: int = result["total"]
	score = final_score  # header counts up to the final total

	# Best time per level (levels) or per size (practice).
	var time_section := "level_times" if mode == Mode.LEVEL else ("daily_times" if mode == Mode.DAILY else "best")
	var key := str(current_level) if mode == Mode.LEVEL else (daily_date if mode == Mode.DAILY else str(practice_n))
	var best_time: float = save.get_value(time_section, key, INF)
	if elapsed < best_time:
		save.set_value(time_section, key, elapsed)

	# Best score per level / daily (practice scores are just for fun).
	var new_best_score := false
	if mode != Mode.PRACTICE:
		var score_section := "level_scores" if mode == Mode.LEVEL else "daily_scores"
		var old_best: int = save.get_value(score_section, key, -1)
		new_best_score = old_best >= 0 and final_score > old_best
		if final_score > old_best:
			save.set_value(score_section, key, final_score)

	var rewards := {}
	if mode == Mode.LEVEL and current_level > highest_completed():
		# Level-up rewards: only the first time a level is beaten.
		save.set_value("progress", "highest", current_level)
		rewards = rewards_for_level(current_level)
		var to_next := REVEAL_EVERY - (current_level % REVEAL_EVERY)
		rewards["title"] = "Level up! You earned"
		rewards["note"] = "Next dog reveal in %d level%s" % [to_next, "" if to_next == 1 else "s"]
	elif mode == Mode.DAILY:
		var before := daily_state()
		var after := Daily.record_completion(before, daily_date)
		if after["last"] != before["last"] or after["streak"] != before["streak"]:
			# First finish of this date: update the streak and give the daily reward.
			save.set_value("daily", "last", after["last"])
			save.set_value("daily", "streak", after["streak"])
			save.set_value("daily", "best", after["best"])
			rewards = rewards_for_daily(after["streak"])
			var to_week: int = DAILY_REVEAL_STREAK - (int(after["streak"]) % DAILY_REVEAL_STREAK)
			rewards["title"] = "%d-day streak! You earned" % after["streak"]
			rewards["note"] = "Bonus dog reveal in %d more day%s" % [to_week, "" if to_week == 1 else "s"]
	_add_item("hints", rewards.get("hints", 0))
	_add_item("reveals", rewards.get("reveals", 0))
	_update_item_badges()
	_save()

	var lines := [
		"Dogs found   %s" % Scoring.fmt(result["play"]),
		"Finish bonus   +%s" % Scoring.fmt(result["finish"]),
		"Speed bonus   +%s" % Scoring.fmt(result["speed"]),
	]
	if result["flawless"] > 0:
		lines.append("Perfect (no mistakes or help)   +%s" % Scoring.fmt(result["flawless"]))
	var msg := "\n".join(lines)
	msg += "\n\nTime %s  ·  Mistakes %d" % [_fmt_time(elapsed), board.mistakes]
	if helpers_used > 0:
		msg += "  ·  Helpers %d" % helpers_used
	_toast("Who's a good puzzler? You are!")
	var token := _load_token
	await get_tree().create_timer(1.2).timeout
	if token != _load_token or playing:
		return
	var head := "Woof woof!"
	var next_text := "Next Puzzle"
	if mode == Mode.LEVEL:
		head = "Level %d done!" % current_level
		next_text = "Next Level"
	elif mode == Mode.DAILY:
		head = "Daily done!"
		next_text = "Menu"
	var score_line := "Score  %s%s" % [Scoring.fmt(final_score), "   New best!" if new_best_score else ""]
	_show_result(head, msg, [[next_text, _on_next_pressed, true], ["Admire", _close_dialog, false]],
			rewards, score_line)


# --- Hints & reveals inventory -----------------------------------------------------------------

## What beating a level for the first time earns.
static func rewards_for_level(level: int) -> Dictionary:
	var r := {"hints": 1}
	if level % REVEAL_EVERY == 0:
		r["reveals"] = 1
	return r


## What finishing a daily for the first time earns: a hint, plus a reveal on every
## 7th day of a streak.
static func rewards_for_daily(streak: int) -> Dictionary:
	var r := {"hints": 1}
	if streak > 0 and streak % DAILY_REVEAL_STREAK == 0:
		r["reveals"] = 1
	return r


func item_count(item: String) -> int:
	var start := START_HINTS if item == "hints" else START_REVEALS
	return int(save.get_value("inventory", item, start))


func _add_item(item: String, amount: int) -> void:
	if amount != 0:
		save.set_value("inventory", item, maxi(0, item_count(item) + amount))


func _update_item_badges() -> void:
	hint_btn.badge = item_count("hints")
	reveal_btn.badge = item_count("reveals")


func _on_next_pressed() -> void:
	if mode == Mode.LEVEL:
		start_level(current_level + 1)
	elif mode == Mode.DAILY:
		show_menu()
	else:
		new_practice_puzzle()


func _on_undo() -> void:
	if playing and mode == Mode.PRACTICE:
		board.undo()


## Light bulb: shows the next logical step (does not just give the answer).
func _on_hint() -> void:
	if not playing:
		return
	if item_count("hints") <= 0:
		_toast("No hints left - beat new levels or the daily to earn more!", true)
		return
	var h := LogicSolver.next_hint(board.n, board.regions, board.dog_cells(), board.paw_cells())
	if h.is_empty():
		_toast("No hint needed here - you've got this!")
		return
	board.apply_hint(h)
	_spend("hints")
	if h["kind"] == "dog":
		_toast("Only one spot is left in this %s - a dog goes on the glowing square!" % h["unit"])
	elif h["rule"] == "groups":
		_toast("Some yards fit exactly into the same rows or columns, so the glowing squares can't have dogs.")
	else:
		_toast("A dog on a glowing square would leave another row, column or yard with no room.")


## Dog button: reveals one correct dog.
func _on_reveal() -> void:
	if not playing:
		return
	if item_count("reveals") <= 0:
		_toast("No reveals left - beat new levels or keep a daily streak to earn more!", true)
		return
	if board.reveal_dog():
		_spend("reveals")
		_toast("A good dog has found its spot!")


func _spend(item: String) -> void:
	_add_item(item, -1)
	_save()
	helpers_used += 1
	_update_item_badges()


func _on_size_selected(idx: int) -> void:
	practice_n = PRACTICE_SIZES[idx]["n"]
	save.set_value("settings", "size", practice_n)
	_save()
	new_practice_puzzle()


func _on_auto_paws_toggled(on: bool) -> void:
	board.auto_paws = on
	board.queue_redraw()
	save.set_value("settings", "auto_paws", on)
	_save()


func _on_sound_toggled(on: bool) -> void:
	Sfx.enabled = on
	Sfx.play("tap")
	save.set_value("settings", "sound", on)
	_save()


func _on_haptics_toggled(on: bool) -> void:
	Haptics.enabled = on
	Haptics.tap()
	save.set_value("settings", "haptics", on)
	_save()


func _toast(text: String, warn := false) -> void:
	status_label.text = text
	status_label.add_theme_color_override("font_color", DANGER if warn else MUTED)


func _fmt_time(t: float) -> String:
	var s := int(t)
	return "%d:%02d" % [s / 60, s % 60]


func _section_for(level: int) -> Dictionary:
	for s in Levels.SECTIONS:
		if level >= s["first"] and (s["last"] == -1 or level <= s["last"]):
			return s
	return Levels.SECTIONS[-1]


# --- Menu screen ----------------------------------------------------------------------------------

func _build_menu() -> void:
	menu_screen = _screen()
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	menu_screen.add_child(center)
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 16)
	vb.custom_minimum_size = Vector2(380, 0)
	center.add_child(vb)

	var icon := TextureRect.new()
	icon.texture = load("res://icon.svg")
	icon.custom_minimum_size = Vector2(120, 120)
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	vb.add_child(icon)

	vb.add_child(_label("Woofdoku", 64, ACCENT_DARK, true))
	var tag := _label("One dog per row, column and yard.\nNo dogs touching!", 20, MUTED)
	vb.add_child(tag)
	vb.add_child(_spacer(6))
	vb.add_child(_build_daily_card())
	vb.add_child(_spacer(4))

	continue_btn = _button("Play Level 1", func(): start_level(next_level()))
	continue_btn.custom_minimum_size = Vector2(0, 72)
	continue_btn.add_theme_font_size_override("font_size", 28)
	_tint_button(continue_btn, ACCENT, Color.WHITE)
	vb.add_child(continue_btn)
	var choose := _button("Choose Level", show_level_select)
	choose.custom_minimum_size = Vector2(0, 60)
	vb.add_child(choose)
	var practice := _button("Practice Mode", start_practice)
	practice.custom_minimum_size = Vector2(0, 60)
	vb.add_child(practice)

	menu_progress = _label("", 18, MUTED)
	vb.add_child(menu_progress)
	total_score_label = _label("", 20, INK, true)
	vb.add_child(total_score_label)


## Front-screen card for today's daily puzzle: date + size, countdown to midnight,
## streak, and a Play button.
func _build_daily_card() -> PanelContainer:
	var card := _card(22, 18)
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 6)
	card.add_child(vb)
	var head := HBoxContainer.new()
	head.alignment = BoxContainer.ALIGNMENT_CENTER
	head.add_theme_constant_override("separation", 8)
	vb.add_child(head)
	head.add_child(UIWidgets.IconView.new("calendar", 34))
	head.add_child(_label("Daily Puzzle", 28, INK, true))
	daily_sub = _label("", 18, MUTED)
	vb.add_child(daily_sub)
	daily_countdown = _label("", 22, ACCENT_DARK, true)
	vb.add_child(daily_countdown)
	var streak_row := HBoxContainer.new()
	streak_row.alignment = BoxContainer.ALIGNMENT_CENTER
	streak_row.add_theme_constant_override("separation", 6)
	vb.add_child(streak_row)
	streak_row.add_child(UIWidgets.IconView.new("flame", 26))
	daily_streak_label = _label("", 19, INK, true)
	streak_row.add_child(daily_streak_label)
	vb.add_child(_spacer(4))
	daily_btn = _button("Play Daily", start_daily)
	daily_btn.custom_minimum_size = Vector2(0, 58)
	daily_btn.add_theme_font_size_override("font_size", 24)
	vb.add_child(daily_btn)
	return card


# --- Level select screen ---------------------------------------------------------------------------

func _build_select() -> void:
	select_screen = _screen()
	var vb := _margin_vbox(select_screen, 18)
	var top := HBoxContainer.new()
	vb.add_child(top)
	var back := UIWidgets.RoundButton.new("back", 60)
	back.pressed.connect(show_menu)
	top.add_child(back)
	var t := _label("Levels", 36, INK, true)
	t.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(t)
	top.add_child(_spacer(0, 60))

	select_scroll = ScrollContainer.new()
	select_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	select_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	vb.add_child(select_scroll)
	select_list = VBoxContainer.new()
	select_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	select_list.add_theme_constant_override("separation", 10)
	select_scroll.add_child(select_list)


func _populate_level_select() -> void:
	for c in select_list.get_children():
		c.queue_free()
	var nxt := next_level()
	var focus_btn: Button = null
	for s in Levels.SECTIONS:
		var first: int = s["first"]
		var last: int = maxi(nxt, first) if s["last"] == -1 else s["last"]
		var head := _label("%s  ·  %d-%s" % [s["title"], first,
				"∞" if s["last"] == -1 else str(last)], 22, INK, true)
		head.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
		select_list.add_child(head)
		var sub := _label(s["sub"], 16, MUTED)
		sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
		select_list.add_child(sub)
		var grid := GridContainer.new()
		grid.columns = 6
		grid.add_theme_constant_override("h_separation", 10)
		grid.add_theme_constant_override("v_separation", 10)
		select_list.add_child(grid)
		for level in range(first, last + 1):
			var b := Button.new()
			b.text = str(level)
			b.custom_minimum_size = Vector2(96, 64)
			b.focus_mode = Control.FOCUS_NONE
			b.add_theme_font_override("font", bold_font)
			if level > nxt:
				b.disabled = true
			elif level < nxt or is_completed(level):
				_tint_button(b, DONE_GREEN, Color.WHITE)
			else:
				_tint_button(b, ACCENT, Color.WHITE)
				focus_btn = b
			b.pressed.connect(start_level.bind(level))
			grid.add_child(b)
		select_list.add_child(_spacer(8))
	if focus_btn:
		await get_tree().process_frame
		await get_tree().process_frame
		if is_instance_valid(focus_btn):
			select_scroll.ensure_control_visible(focus_btn)


# --- Play screen ---------------------------------------------------------------------------------

func _build_play() -> void:
	play_screen = _screen()
	var vb := _margin_vbox(play_screen, 14)
	play_vb = vb
	vb.resized.connect(_fit_board)

	# On tall screens the leftover height is split between this spacer and the one
	# under the board, so the header + board sit centered above the bottom buttons.
	play_top_spacer = _spacer(0)
	play_top_spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	vb.add_child(play_top_spacer)

	# Top bar: back | Level / Score / Difficulty | settings
	var top := HBoxContainer.new()
	vb.add_child(top)
	var back := UIWidgets.RoundButton.new("back", 64)
	back.pressed.connect(_on_back)
	top.add_child(back)
	var stats := HBoxContainer.new()
	stats.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	stats.alignment = BoxContainer.ALIGNMENT_CENTER
	stats.add_theme_constant_override("separation", 40)
	top.add_child(stats)
	var col1 := _stat_column(stats, "Level")
	level_caption = col1[0]
	level_value = col1[1]
	score_value = _stat_column(stats, "Score")[1]
	score_value.custom_minimum_size = Vector2(110, 0)
	var col3 := VBoxContainer.new()
	col3.add_theme_constant_override("separation", -2)
	stats.add_child(col3)
	var flame := UIWidgets.IconView.new("flame", 26)
	flame.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	col3.add_child(flame)
	diff_value = _label("Hard", 28, INK, true)
	col3.add_child(diff_value)
	var gear := UIWidgets.RoundButton.new("gear", 64)
	gear.pressed.connect(_open_settings)
	top.add_child(gear)

	# Pills: dog counter, timer and bone lives.
	var pills := HBoxContainer.new()
	pills.alignment = BoxContainer.ALIGNMENT_CENTER
	pills.add_theme_constant_override("separation", 14)
	vb.add_child(pills)
	var dog_pill := _pill(pills)
	dog_pill.add_child(UIWidgets.IconView.new("dog", 40))
	dogs_label = _label("0/0", 22, DONE_GREEN.darkened(0.15), true)
	dog_pill.add_child(dogs_label)
	var time_pill := _pill(pills)
	time_pill.add_child(UIWidgets.IconView.new("clock", 30))
	timer_value = _label("0:00", 22, INK, true)
	timer_value.custom_minimum_size = Vector2(56, 0)
	time_pill.add_child(timer_value)
	var life_pill := _pill(pills)
	for k in Board.MAX_MISTAKES:
		var bone := UIWidgets.IconView.new("bone", 36, Color("e0a253"))
		life_pill.add_child(bone)
		lives.append(bone)

	# Practice size picker (practice mode only).
	practice_bar = HBoxContainer.new()
	practice_bar.alignment = BoxContainer.ALIGNMENT_CENTER
	practice_bar.add_theme_constant_override("separation", 10)
	vb.add_child(practice_bar)
	size_select = OptionButton.new()
	size_select.focus_mode = Control.FOCUS_NONE
	for i in PRACTICE_SIZES.size():
		size_select.add_item(PRACTICE_SIZES[i]["name"], i)
		if PRACTICE_SIZES[i]["n"] == practice_n:
			size_select.select(i)
	size_select.item_selected.connect(_on_size_selected)
	practice_bar.add_child(size_select)
	practice_bar.add_child(_button("New Puzzle", new_practice_puzzle))

	# Rule chips.
	var rules_card := _card(12, 10)
	vb.add_child(rules_card)
	var chips := HBoxContainer.new()
	chips.add_theme_constant_override("separation", 8)
	rules_card.add_child(chips)
	for text in ["1 dog per color", "1 dog per row and column", "Dogs can't touch"]:
		var chip := PanelContainer.new()
		chip.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		chip.add_theme_stylebox_override("panel", _flat(CHIP, 10, 8))
		var l := _label(text, 17, INK)
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		l.size_flags_vertical = Control.SIZE_EXPAND_FILL
		chip.add_child(l)
		chips.add_child(chip)

	# Board.
	board = Board.new()
	board.size_flags_vertical = Control.SIZE_FILL  # height set by _fit_board()
	board.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	board.custom_minimum_size = Vector2(200, 300)
	board.auto_paws = bool(save.get_value("settings", "auto_paws", true))
	board.board_changed.connect(_on_board_changed)
	board.solved.connect(_on_solved)
	board.mistake_made.connect(_on_mistake)
	board.dog_found.connect(_on_dog_found)
	board.failed.connect(_on_failed)
	vb.add_child(board)

	play_mid_spacer = _spacer(0)
	play_mid_spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	vb.add_child(play_mid_spacer)

	status_label = _label("", 18, MUTED)
	status_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	vb.add_child(status_label)

	# Bottom round buttons.
	var bottom := HBoxContainer.new()
	bottom.alignment = BoxContainer.ALIGNMENT_CENTER
	bottom.add_theme_constant_override("separation", 56)
	vb.add_child(bottom)
	undo_btn = UIWidgets.RoundButton.new("undo", 96)
	undo_btn.pressed.connect(_on_undo)
	bottom.add_child(undo_btn)
	hint_btn = UIWidgets.RoundButton.new("bulb", 96)
	hint_btn.pressed.connect(_on_hint)
	bottom.add_child(hint_btn)
	reveal_btn = UIWidgets.RoundButton.new("dog", 96)
	reveal_btn.pressed.connect(_on_reveal)
	bottom.add_child(reveal_btn)
	_update_item_badges()
	vb.add_child(_spacer(10))


## Makes the board a square as wide as the screen allows, shrinking it only when
## the screen is too short to fit everything else.
func _fit_board() -> void:
	if play_vb == null or board == null:
		return
	var others := 0.0
	var visible_count := 0
	for c in play_vb.get_children():
		var ctl := c as Control
		if ctl == null or not ctl.visible:
			continue
		visible_count += 1
		if ctl != board and ctl != play_top_spacer and ctl != play_mid_spacer:
			others += ctl.get_combined_minimum_size().y
	var seps := float(play_vb.get_theme_constant("separation")) * maxf(0.0, visible_count - 1)
	# Measure the screen (not the column, which grows if the board is too tall).
	var margin := play_vb.get_parent() as MarginContainer
	var screen_h := play_screen.size.y - margin.get_theme_constant("margin_top") \
			- margin.get_theme_constant("margin_bottom")
	var avail := screen_h - others - seps
	var h := floorf(clampf(minf(play_vb.size.x, avail), 200.0, 4000.0))
	if absf(board.custom_minimum_size.y - h) >= 1.0:
		board.custom_minimum_size = Vector2(200, h)


func _stat_column(parent: Control, caption: String) -> Array:
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", -2)
	parent.add_child(col)
	var cap := _label(caption, 20, MUTED)
	col.add_child(cap)
	var val := _label("-", 28, INK, true)
	col.add_child(val)
	return [cap, val]


func _pill(parent: Control) -> HBoxContainer:
	var p := PanelContainer.new()
	var sb := _flat(Color.WHITE, 30, 0)
	sb.content_margin_left = 16
	sb.content_margin_right = 18
	sb.content_margin_top = 4
	sb.content_margin_bottom = 4
	p.add_theme_stylebox_override("panel", sb)
	parent.add_child(p)
	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 6)
	p.add_child(hb)
	return hb


# --- Dialogs ---------------------------------------------------------------------------------

func _build_dialogs() -> void:
	dim = ColorRect.new()
	dim.color = Color(0.25, 0.15, 0.1, 0.35)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_STOP
	dim.visible = false
	add_child(dim)
	dialog_holder = CenterContainer.new()
	dialog_holder.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dim.add_child(dialog_holder)

	settings_card = _card(28, 28)
	settings_card.custom_minimum_size = Vector2(440, 0)
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 14)
	settings_card.add_child(vb)
	vb.add_child(_label("Settings", 34, INK, true))
	var auto := _check("Auto paws (show ruled-out squares)", board.auto_paws, _on_auto_paws_toggled)
	vb.add_child(auto)
	vb.add_child(_check("Vibration", Haptics.enabled, _on_haptics_toggled))
	vb.add_child(_check("Sound effects", Sfx.enabled, _on_sound_toggled))
	vb.add_child(_spacer(4))
	settings_restart = _button("Restart puzzle", _settings_restart)
	vb.add_child(settings_restart)
	vb.add_child(_button("Clear board", _settings_clear))
	settings_levels = _button("Main menu", show_menu)
	vb.add_child(settings_levels)
	var close := _button("Close", _close_dialog)
	_tint_button(close, ACCENT, Color.WHITE)
	vb.add_child(close)


func _settings_restart() -> void:
	_close_dialog()
	retry_puzzle()


func _settings_clear() -> void:
	_close_dialog()
	board.clear_board()


func _open_settings() -> void:
	_open_dialog(settings_card)


func _open_dialog(card: Control) -> void:
	for c in dialog_holder.get_children():
		dialog_holder.remove_child(c)
		if c != settings_card:
			c.queue_free()
	dialog_holder.add_child(card)
	dim.visible = true


## "Level up!" strip on the win card: each earned item pops in one after another.
func _add_rewards(parent: VBoxContainer, rewards: Dictionary) -> void:
	var box := PanelContainer.new()
	box.add_theme_stylebox_override("panel", _flat(CHIP, 16, 12))
	parent.add_child(box)
	var inner := VBoxContainer.new()
	inner.add_theme_constant_override("separation", 6)
	box.add_child(inner)
	inner.add_child(_label(rewards.get("title", "You earned"), 18, MUTED, true))
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 28)
	inner.add_child(row)
	var delay := 0.25
	for item in [["hints", "bulb"], ["reveals", "dog"]]:
		var amount: int = rewards.get(item[0], 0)
		if amount <= 0:
			continue
		var chip := HBoxContainer.new()
		chip.add_theme_constant_override("separation", 4)
		chip.add_child(UIWidgets.IconView.new(item[1], 44))
		chip.add_child(_label("+%d" % amount, 28, DONE_GREEN.darkened(0.15), true))
		row.add_child(chip)
		chip.modulate.a = 0.0
		chip.scale = Vector2(0.4, 0.4)
		chip.resized.connect(func(): chip.pivot_offset = chip.size * 0.5)
		var tw := chip.create_tween()
		tw.tween_interval(delay)
		tw.tween_callback(Haptics.tap)
		tw.tween_property(chip, "modulate:a", 1.0, 0.15)
		tw.parallel().tween_property(chip, "scale", Vector2.ONE, 0.45) \
				.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		delay += 0.3
	if rewards.has("note"):
		inner.add_child(_label(rewards["note"], 16, MUTED))


func _close_dialog() -> void:
	if dim:
		dim.visible = false


func _show_result(head: String, body: String, buttons: Array, rewards := {}, score_line := "") -> void:
	var card := _card(32, 30)
	card.custom_minimum_size = Vector2(460, 0)
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 14)
	card.add_child(vb)
	var dog := UIWidgets.IconView.new("dog", 88)
	dog.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	vb.add_child(dog)
	vb.add_child(_label(head, 36, ACCENT_DARK, true))
	if score_line != "":
		vb.add_child(_label(score_line, 30, INK, true))
	vb.add_child(_label(body, 19, INK))
	if rewards.has("hints") or rewards.has("reveals"):
		_add_rewards(vb, rewards)
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 12)
	vb.add_child(row)
	for b in buttons:
		var btn := _button(b[0], b[1])
		btn.custom_minimum_size = Vector2(150, 56)
		if b[2]:
			_tint_button(btn, ACCENT, Color.WHITE)
		row.add_child(btn)
	_open_dialog(card)


# --- UI helpers ------------------------------------------------------------------------------------

func _screen() -> Control:
	var c := Control.new()
	c.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(c)
	return c


func _margin_vbox(parent: Control, sep: int) -> VBoxContainer:
	var margin := MarginContainer.new()
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for side in ["left", "right"]:
		margin.add_theme_constant_override("margin_" + side, 18)
	margin.add_theme_constant_override("margin_top", 22)
	margin.add_theme_constant_override("margin_bottom", 18)
	parent.add_child(margin)
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", sep)
	margin.add_child(vb)
	return vb


func _label(text: String, font_size: int, col: Color, bold := false) -> Label:
	var l := Label.new()
	l.text = text
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.add_theme_font_size_override("font_size", font_size)
	l.add_theme_color_override("font_color", col)
	if bold:
		l.add_theme_font_override("font", bold_font)
	return l


func _spacer(h: int, w: int = 0) -> Control:
	var c := Control.new()
	c.custom_minimum_size = Vector2(w, h)
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return c


func _flat(col: Color, radius: int, margin: int) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = col
	sb.set_corner_radius_all(radius)
	sb.set_content_margin_all(margin)
	sb.anti_aliasing = true
	return sb


func _card(radius: int, margin: int) -> PanelContainer:
	var p := PanelContainer.new()
	var sb := _flat(Color.WHITE, radius, margin)
	sb.shadow_color = Color(0.4, 0.25, 0.15, 0.08)
	sb.shadow_size = 6
	sb.shadow_offset = Vector2(0, 2)
	p.add_theme_stylebox_override("panel", sb)
	return p


func _button(text: String, cb: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.pressed.connect(cb)
	b.focus_mode = Control.FOCUS_NONE
	b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	b.add_theme_font_override("font", bold_font)
	return b


func _check(text: String, on: bool, cb: Callable) -> CheckButton:
	var c := CheckButton.new()
	c.text = text
	c.focus_mode = Control.FOCUS_NONE
	c.button_pressed = on
	c.toggled.connect(cb)
	return c


func _tint_button(b: Button, col: Color, text_col: Color) -> void:
	for state in ["normal", "hover", "pressed"]:
		var sb: StyleBoxFlat = theme.get_stylebox(state, "Button").duplicate()
		sb.bg_color = col.lightened(0.08) if state == "hover" else (col.darkened(0.1) if state == "pressed" else col)
		b.add_theme_stylebox_override(state, sb)
	for key in ["font_color", "font_hover_color", "font_pressed_color"]:
		b.add_theme_color_override(key, text_col)


func _make_theme() -> Theme:
	var t := Theme.new()
	t.default_font_size = 20
	t.set_color("font_color", "Label", INK)
	for state in ["normal", "hover", "pressed", "disabled", "focus"]:
		var sb := _flat(Color.WHITE, 18, 10)
		sb.content_margin_left = 22
		sb.content_margin_right = 22
		sb.shadow_color = Color(0.4, 0.25, 0.15, 0.08)
		sb.shadow_size = 4
		sb.shadow_offset = Vector2(0, 2)
		match state:
			"hover": sb.bg_color = Color("fffaf6")
			"pressed": sb.bg_color = Color("f1e7df")
			"disabled":
				sb.bg_color = LOCKED_BG
				sb.shadow_size = 0
			"focus": sb.draw_center = false
		t.set_stylebox(state, "Button", sb)
		t.set_stylebox(state, "OptionButton", sb)
	for type in ["Button", "OptionButton", "CheckButton"]:
		t.set_color("font_color", type, INK)
		t.set_color("font_hover_color", type, INK)
		t.set_color("font_pressed_color", type, INK)
		t.set_color("font_hover_pressed_color", type, INK)
		t.set_color("font_disabled_color", type, Color(MUTED, 0.6))
	for state in ["normal", "hover", "pressed", "hover_pressed", "focus"]:
		var flat := _flat(CHIP if state != "focus" else Color(0, 0, 0, 0), 14, 10)
		flat.content_margin_left = 16
		flat.content_margin_right = 12
		t.set_stylebox(state, "CheckButton", flat)
	var popup := _flat(Color.WHITE, 14, 8)
	t.set_stylebox("panel", "PopupMenu", popup)
	t.set_color("font_color", "PopupMenu", INK)
	t.set_color("font_hover_color", "PopupMenu", ACCENT_DARK)
	t.set_stylebox("hover", "PopupMenu", _flat(CHIP, 8, 4))
	# Scrollbar
	var grab := _flat(Color(MUTED, 0.6), 6, 0)
	t.set_stylebox("grabber", "VScrollBar", grab)
	t.set_stylebox("grabber_highlight", "VScrollBar", grab)
	t.set_stylebox("grabber_pressed", "VScrollBar", grab)
	var track := _flat(Color(INK, 0.06), 6, 0)
	track.content_margin_left = 5
	track.content_margin_right = 5
	t.set_stylebox("scroll", "VScrollBar", track)
	return t
