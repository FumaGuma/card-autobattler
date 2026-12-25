extends Node
## Lists the game's unmerged branches and plays any of them with one click. Lives in the tray and looks for
## new branches and commits by itself.
## It never touches the project folder's own files: each branch gets a copy in build/branches, made from its
## latest commit. Changes that are not committed yet are not in it.
## `-- --hidden` starts it in the tray, `-- --play=branch` plays a branch at once.

const REFRESH_SECONDS := 5.0
## Only this computer can reach it. A second start uses it to open the first one's window.
const PORT := 47831
const PAPER := Color(0.85, 0.77, 0.61)
const INK := Color(0.17, 0.11, 0.07)
const LEATHER := Color(0.27, 0.16, 0.10)
const BRASS := Color(0.74, 0.57, 0.27)
const CREAM := Color(0.96, 0.90, 0.77)
const GREEN := Color(0.24, 0.42, 0.20)

var _repo := ""
var _server := TCPServer.new()
var _window: Window
var _list: VBoxContainer
var _status: Label
## What git listed last: [{"name", "commit", "age", "subject"}], main first.
var _branches: Array[Dictionary] = []
var _loaded := false
## Branches seen since the window was last closed keep their "New" mark until then.
var _known := {}
var _new := {}
## Branch name -> process id of its running game.
var _running := {}
## The branch being prepared, "" for none.
var _preparing := ""
var _problem := ""
var _list_thread: Thread
var _play_thread: Thread
var _wait := 0.0
var _shown_state := ""


func _ready() -> void:
	get_tree().auto_accept_quit = false
	# Windows moves a window that starts off screen back onto it, but lets it leave afterwards.
	get_window().position = Vector2i(-32000, -32000)
	if _server.listen(PORT, "127.0.0.1") != OK:
		_open_first_one()
		return
	_repo = _find_repo()
	_build_window()
	_build_tray()
	var args := OS.get_cmdline_user_args()
	if not args.has("--hidden"):
		_show_window()
	if _repo.is_empty():
		_problem = "This app has to be inside the game's git folder."
		_show_branches()
		return
	_refresh()
	for arg in args:
		if arg.begins_with("--play="):
			while not _loaded:
				await get_tree().process_frame
			for branch in _branches:
				if branch["name"] == arg.trim_prefix("--play="):
					_play(branch)


func _exit_tree() -> void:
	for thread: Thread in [_list_thread, _play_thread]:
		if thread:
			thread.wait_to_finish()


func _open_first_one() -> void:
	var client := StreamPeerTCP.new()
	client.connect_to_host("127.0.0.1", PORT)
	for i in 100:
		client.poll()
		if client.get_status() != StreamPeerTCP.STATUS_CONNECTING:
			break
		await get_tree().create_timer(0.02).timeout
	client.disconnect_from_host()
	get_tree().quit()


func _process(delta: float) -> void:
	if _repo.is_empty():
		return
	if _server.is_connection_available():
		_server.take_connection()
		_show_window()
	for branch: String in _running.keys():
		if not OS.is_process_running(_running[branch]):
			_running.erase(branch)
	_wait += delta
	if _wait >= REFRESH_SECONDS:
		_refresh()
	_show_branches()


# --- Git, always in a thread, so the window never freezes ---

## The nearest folder above this app with a real .git folder. Worktrees only have a .git file.
func _find_repo() -> String:
	var path := ProjectSettings.globalize_path("res://").trim_suffix("/")
	while path.get_base_dir() != path:
		if DirAccess.dir_exists_absolute(path + "/.git"):
			return path
		path = path.get_base_dir()
	return ""


func _refresh() -> void:
	_wait = 0.0
	if _list_thread:
		return
	_list_thread = Thread.new()
	_list_thread.start(_read_branches)


func _read_branches() -> void:
	var format := "--format=%(refname:short)%09%(objectname)%09%(committerdate:relative)%09%(subject)"
	var found: Array[Dictionary] = []
	var output: Array = []
	var failed := false
	for filter: Array in [["refs/heads/main"], ["--no-merged", "main", "--sort=-committerdate", "refs/heads"]]:
		output.clear()
		if OS.execute("git", ["-C", _repo, "for-each-ref", format] + filter, output) != 0:
			failed = true
			break
		for line in String(output[0]).split("\n", false):
			var parts := line.strip_edges().split("\t")
			if parts.size() >= 4:
				found.append({"name": parts[0], "commit": parts[1], "age": parts[2], "subject": parts[3]})
	_branches_read.call_deferred(found, failed)


func _branches_read(found: Array[Dictionary], failed: bool) -> void:
	_list_thread.wait_to_finish()
	_list_thread = null
	if failed:
		_problem = "Git could not list the branches. Trying again."
		return
	if _problem.begins_with("Git could not list"):
		_problem = ""
	for branch in found:
		if _loaded and not _known.has(branch["name"]):
			_new[branch["name"]] = true
		_known[branch["name"]] = true
	_branches = found
	_loaded = true


func _play(branch: Dictionary) -> void:
	if not _preparing.is_empty() or _running.has(branch["name"]):
		return
	_problem = ""
	_preparing = branch["name"]
	if _play_thread:
		_play_thread.wait_to_finish()
	_play_thread = Thread.new()
	_play_thread.start(_prepare.bind(branch))


## Brings the branch's copy up to its latest commit. Git and Godot only redo what changed since last time.
func _prepare(branch: Dictionary) -> void:
	var folder := "%s/build/branches/%s" % [_repo, String(branch["name"]).replace("/", "__")]
	var stamp := folder + ".commit"
	if FileAccess.get_file_as_string(stamp) != branch["commit"] or not DirAccess.dir_exists_absolute(folder):
		DirAccess.make_dir_recursive_absolute(folder)
		DirAccess.remove_absolute(stamp)
		var output: Array = []
		# An index of its own keeps this apart from whatever is checked out or staged in the project folder.
		OS.set_environment("GIT_INDEX_FILE", folder + ".index")
		var code := OS.execute("git", ["--git-dir=%s/.git" % _repo, "--work-tree=" + folder, "read-tree", "--reset", "-u", branch["commit"]], output, true)
		OS.unset_environment("GIT_INDEX_FILE")
		if code != 0:
			_prepared.call_deferred(branch["name"], "", "Git could not copy %s: %s" % [branch["name"], "".join(output).strip_edges().left(200)])
			return
		OS.execute(OS.get_executable_path(), ["--headless", "--path", folder, "--import"])
		var file := FileAccess.open(stamp, FileAccess.WRITE)
		file.store_string(branch["commit"])
		file.close()
	_prepared.call_deferred(branch["name"], folder, "")


func _prepared(branch: String, folder: String, problem: String) -> void:
	_preparing = ""
	_problem = problem
	if folder.is_empty():
		return
	var pid := OS.create_process(OS.get_executable_path(), ["--path", folder])
	if pid > 0:
		_running[branch] = pid
	else:
		_problem = "%s did not start." % branch


# --- Window and tray ---

func _build_window() -> void:
	_window = Window.new()
	_window.title = "Branch Player"
	var zoom := maxf(1.0, DisplayServer.screen_get_dpi(DisplayServer.get_primary_screen()) / 96.0)
	_window.content_scale_factor = zoom
	_window.size = Vector2i(Vector2(660, 480) * zoom)
	_window.min_size = Vector2i(Vector2(460, 260) * zoom)
	_window.initial_position = Window.WINDOW_INITIAL_POSITION_CENTER_PRIMARY_SCREEN
	_window.visible = false
	_window.close_requested.connect(_hide_window)
	add_child(_window)
	var back := ColorRect.new()
	back.color = INK
	back.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_window.add_child(back)
	var margin := MarginContainer.new()
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for side: String in ["left", "top", "right", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 16)
	_window.add_child(margin)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 12)
	margin.add_child(column)
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	column.add_child(scroll)
	_list = VBoxContainer.new()
	_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_list.add_theme_constant_override("separation", 8)
	scroll.add_child(_list)
	_status = _label("Looking for branches", 14, CREAM)
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	column.add_child(_status)
	if OS.get_name() == "Windows":
		var startup := CheckBox.new()
		startup.text = "Start in the tray when I sign in to Windows"
		startup.focus_mode = Control.FOCUS_NONE
		for look: String in ["font_color", "font_hover_color", "font_pressed_color", "font_hover_pressed_color"]:
			startup.add_theme_color_override(look, INK)
		for look: String in ["normal", "hover", "pressed", "hover_pressed"]:
			startup.add_theme_stylebox_override(look, _box(BRASS, 6))
		startup.button_pressed = FileAccess.file_exists(_startup_file())
		startup.toggled.connect(_set_startup)
		column.add_child(startup)


func _build_tray() -> void:
	var image := Image.create(32, 32, false, Image.FORMAT_RGBA8)
	for y in 32:
		for x in 32:
			var in_disc := Vector2(x - 15.5, y - 15.5).length() < 15.5
			var in_arrow := x >= 11 and x <= 24 and absf(y - 15.5) <= (24 - x) * 0.62
			image.set_pixel(x, y, INK if in_arrow else BRASS if in_disc else Color.TRANSPARENT)
	var icon := ImageTexture.create_from_image(image)
	DisplayServer.set_icon(image)
	var menu := PopupMenu.new()
	menu.name = "TrayMenu"
	menu.add_item("Open", 0)
	menu.add_item("Quit", 1)
	menu.id_pressed.connect(func(id: int) -> void:
		if id == 0:
			_show_window()
		else:
			get_tree().quit())
	add_child(menu)
	var tray := StatusIndicator.new()
	tray.icon = icon
	tray.tooltip = "Branch Player"
	add_child(tray)
	tray.menu = tray.get_path_to(menu)
	tray.pressed.connect(func(button: int, _at: Vector2i) -> void:
		if button == MOUSE_BUTTON_LEFT:
			_show_window())


func _show_window() -> void:
	_window.show()
	if _window.mode == Window.MODE_MINIMIZED:
		_window.mode = Window.MODE_WINDOWED
	_window.grab_focus()


func _hide_window() -> void:
	_new.clear()
	_window.hide()


## Rebuilds the list, but only when something in it changed.
func _show_branches() -> void:
	var state := str([_branches, _new, _running.keys(), _preparing, _problem, _loaded])
	if state == _shown_state:
		return
	_shown_state = state
	for child in _list.get_children():
		child.queue_free()
	for branch in _branches:
		_list.add_child(_branch_row(branch))
	if not _problem.is_empty():
		_status.text = _problem
	elif not _preparing.is_empty():
		_status.text = "Getting the latest %s ready. This takes about 15 seconds, and only after a new commit." % _preparing
	elif _loaded:
		_status.text = "%d unmerged. New branches show up by themselves. Closing this window keeps it in the tray." % (_branches.size() - 1)


func _branch_row(branch: Dictionary) -> Control:
	var branch_name: String = branch["name"]
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", _box(PAPER, 12))
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	panel.add_child(row)
	var texts := VBoxContainer.new()
	texts.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	texts.add_theme_constant_override("separation", 0)
	row.add_child(texts)
	var title := branch_name
	if branch_name == "main":
		title += "  (the merged game)"
	elif _new.has(branch_name):
		title += "  (new)"
	texts.add_child(_label(title, 19, INK))
	var subject := _label("%s, %s" % [branch["subject"], branch["age"]], 14, Color(INK, 0.75))
	subject.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	subject.tooltip_text = subject.text
	subject.mouse_filter = Control.MOUSE_FILTER_PASS
	texts.add_child(subject)
	var play := Button.new()
	play.text = "Running" if _running.has(branch_name) else "Preparing" if _preparing == branch_name else "Play"
	play.disabled = play.text != "Play" or not _preparing.is_empty()
	play.focus_mode = Control.FOCUS_NONE
	play.custom_minimum_size = Vector2(110, 40)
	play.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	play.add_theme_font_size_override("font_size", 17)
	play.add_theme_stylebox_override("normal", _box(GREEN, 6))
	play.add_theme_stylebox_override("hover", _box(GREEN.lightened(0.15), 6))
	play.add_theme_stylebox_override("pressed", _box(GREEN.darkened(0.2), 6))
	play.add_theme_stylebox_override("disabled", _box(LEATHER, 6))
	play.add_theme_color_override("font_color", CREAM)
	play.add_theme_color_override("font_disabled_color", Color(CREAM, 0.7))
	play.pressed.connect(_play.bind(branch))
	row.add_child(play)
	return panel


func _label(text: String, font_size: int, color: Color) -> Label:
	var label := Label.new()
	label.text = text
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	return label


func _box(color: Color, padding: int) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = color
	box.set_corner_radius_all(6)
	box.set_content_margin_all(padding)
	return box


# --- Starting with Windows ---

func _startup_file() -> String:
	return OS.get_environment("APPDATA").replace("\\", "/") + "/Microsoft/Windows/Start Menu/Programs/Startup/Branch Player.cmd"


func _set_startup(on: bool) -> void:
	if not on:
		DirAccess.remove_absolute(_startup_file())
		return
	var file := FileAccess.open(_startup_file(), FileAccess.WRITE)
	if file == null:
		_problem = "Could not add it to Windows startup."
		return
	file.store_string("@start \"\" \"%s\" --path \"%s\" -- --hidden\r\n" % [
		OS.get_executable_path().replace("/", "\\"), ProjectSettings.globalize_path("res://").trim_suffix("/").replace("/", "\\")])
	file.close()
