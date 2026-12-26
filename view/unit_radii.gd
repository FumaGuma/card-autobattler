extends Control
## Rings on the map that show how far units reach, drawn under the units and cut off at the map's edge.
## Only the labels lie on top of the units.
## Zones that matter to everyone near them (taunts, auras, shield pulses) always show faintly. Terror only flashes when
## it goes off. The rest (attack range, flee distance, splash and so on) only shows for the unit under the mouse, with a
## label on each ring.
## A unit is inside a ring when its center is.

const MAP_MARGIN := 10.0
const FADE_TIME := 0.15
const ARRIVE_TIME := 0.4
## How long the ring of a "flash" zone stays after its pulse, in effect seconds.
const PULSE_TIME := 1.1
const PULSE_LABELS := {"fear": "Terror", "shield": "Shields", "hex": "Hex", "devour": "Devours", "sacrifice": "Sacrifices"}
const FAINT_LINE := 0.5
const FAINT_FILL := 0.05
const FONT_SIZE := 15
## Attack range is measured between edges, so this stands in for the size of a normal target.
const TARGET_RADIUS := 12.0
const REACH := Color(0.17, 0.11, 0.07)
const FLEE := Color(0.60, 0.33, 0.0)
const BLAST := Color(0.62, 0.17, 0.02)
const GUARD := Color(0.10, 0.33, 0.36)
const HOLY := Color(0.99, 0.93, 0.66)
## Where a label may sit on its ring, best first, as angles for a unit facing right. The details panel opens
## above or below the unit, so the sides come first.
const LABEL_ANGLES := [0.0, PI, -0.35, PI + 0.35, 0.35, PI - 0.35, -0.8, PI + 0.8, 0.8, PI - 0.8, -PI / 2.0, PI / 2.0]

var _views: Dictionary = {}
var _sim: BattleSim
var _hovered := 0
## Per uid: {"shown", "hover", "pulse"}, all 0 to 1, and "timer", the unit's pulse timer in the last frame.
var _fades: Dictionary = {}
## {"spot": Rect2, "text", "color"}, collected while drawing the rings.
var _labels: Array[Dictionary] = []
var _label_layer: Control


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	clip_contents = true
	var map := BattleSim.FIELD.grow(MAP_MARGIN)
	position = map.position
	size = map.size
	_label_layer = Control.new()
	_label_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_label_layer.z_index = 1500
	_label_layer.draw.connect(_draw_labels)
	add_child(_label_layer)


func sync(views: Dictionary, sim: BattleSim, hovered: int, delta: float, effect_delta: float) -> void:
	_views = views
	_sim = sim
	_hovered = hovered
	for uid: int in _fades.keys():
		if not views.has(uid):
			_fades.erase(uid)
	for uid: int in views:
		var unit: SimUnit = views[uid].unit
		var fade: Dictionary = _fades.get_or_add(uid, {"shown": 0.0, "hover": 0.0, "pulse": 0.0, "timer": float(unit.def.get("pulse", {}).get("first", 0.0))})
		var alive := unit.is_alive()
		fade["shown"] = move_toward(fade["shown"], 1.0 if alive else 0.0, delta / ARRIVE_TIME)
		fade["hover"] = move_toward(fade["hover"], 1.0 if alive and uid == hovered else 0.0, delta / FADE_TIME)
		# The timer only ever jumps up when the pulse has just gone off.
		fade["pulse"] = 1.0 if unit.pulse_timer > fade["timer"] else move_toward(fade["pulse"], 0.0, effect_delta / PULSE_TIME)
		fade["timer"] = unit.pulse_timer
	queue_redraw()
	_label_layer.queue_redraw()


## Zones that everyone on the field should know about: {"radius", "label", "style"}. With "flash", only when they go off.
static func zones(def: Dictionary) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if def.has("taunt"):
		out.append({"radius": float(def["taunt"]), "label": "Taunt", "style": "pull"})
	if def.has("aura"):
		out.append({"radius": float(def["aura"]["radius"]), "label": "Aura", "style": "solid"})
	if def.has("pulse"):
		var pulse: Dictionary = def["pulse"]
		# Drums and mirrors work across the whole field, so they have no ring.
		for effect: String in PULSE_LABELS:
			if pulse.has(effect):
				out.append({"radius": float(pulse["radius"]), "label": PULSE_LABELS[effect], "style": "dashed", "flash": effect == "fear"})
	return out


func _draw() -> void:
	draw_set_transform(-position)
	_labels.clear()
	for uid: int in _views:
		var fade: Dictionary = _fades[uid]
		var view: UnitView = _views[uid]
		if view.unit.hex_left > 0.0:
			continue
		for zone in zones(view.unit.def):
			var strength := 1.0
			if zone.get("flash", false):
				strength = maxf(ease(fade["pulse"], 0.5), fade["hover"])
			_draw_zone(view, zone, fade["shown"], fade["hover"], strength)
	# The hovered unit goes last, over the others that are still fading out.
	for uid: int in _views:
		if uid != _hovered and _fades[uid]["hover"] > 0.0:
			_draw_details(_views[uid], _fades[uid]["hover"])
	if _views.has(_hovered):
		_draw_details(_views[_hovered], _fades[_hovered]["hover"])


func _draw_zone(view: UnitView, zone: Dictionary, shown: float, hover: float, strength: float) -> void:
	if shown * strength <= 0.0:
		return
	var at := view.position
	var radius: float = zone["radius"] * (0.8 + 0.2 * ease(shown, 0.4))
	var side_color: Color = Palette.SIDE[view.unit.side]
	draw_circle(at, radius, Color(side_color, (FAINT_FILL + 0.05 * hover) * shown * strength), true, -1.0, true)
	var line := Color(side_color.darkened(0.25), (FAINT_LINE + 0.45 * hover) * shown * strength)
	var width := 1.5 + hover
	match zone["style"]:
		"pull":
			draw_arc(at, radius, 0.0, TAU, 96, line, width, true)
			# Arrowheads pointing in: enemies are drawn to the unit.
			for i in 12:
				var out := Vector2.from_angle(TAU * i / 12.0)
				var tip := at + out * (radius - 11.0)
				var wing := out.orthogonal() * 5.0
				draw_polyline(PackedVector2Array([tip + out * 6.0 + wing, tip, tip + out * 6.0 - wing]), line, width, true)
		"dashed":
			_draw_dashes(at, radius, line, width, 13.0, 8.0)
		_:
			draw_arc(at, radius, 0.0, TAU, 96, line, width, true)


## Everything else about one unit's reach, plus the labels.
func _draw_details(view: UnitView, fade: float) -> void:
	var unit := view.unit
	var def := unit.def
	var at := view.position
	for zone in zones(def):
		_place_label(at, zone["radius"], zone["label"], Palette.SIDE[unit.side].darkened(0.6), unit.look_dir(), fade)
	if def.has("heal") or float(def.get("damage", 0.0)) > 0.0:
		var reach := unit.radius + float(def["range"]) + TARGET_RADIUS
		draw_arc(at, reach, 0.0, TAU, 128, Color(REACH, 0.75 * fade), 1.8, true)
		if not CardText.is_melee(def):
			_place_label(at, reach, "Healing range" if def.has("heal") else "Range", REACH, unit.look_dir(), fade)
	if def.get("temperament", "") == "scared" and not _sim.aura_at(unit)["fearless"]:
		_draw_detail(at, float(def.get("flee_radius", 0.0)), "Flees", FLEE, -unit.look_dir(), fade)
	if def.has("splash") and unit.target and unit.state == SimUnit.State.ATTACK and _views.has(unit.target.uid):
		_draw_detail(_views[unit.target.uid].position, float(def["splash"]), "Splash", BLAST, unit.look_dir(), fade)
	if def.has("chain") and unit.target and unit.state == SimUnit.State.ATTACK and _views.has(unit.target.uid):
		_draw_detail(_views[unit.target.uid].position, float(def["chain"]["radius"]), "Jumps", BLAST, unit.look_dir(), fade)
	if def.has("breath"):
		_draw_detail(at, float(def["breath"]["range"]), "Fire breath", BLAST, unit.look_dir(), fade)
	if def.has("puppets"):
		_draw_detail(at, float(def["puppets"]["range"]), "Strings", REACH, unit.look_dir(), fade)
	if def.has("lob"):
		_draw_detail(at, float(def["lob"]["range"]), "Throws barrels", REACH, unit.look_dir(), fade)
	if def.has("feed"):
		_draw_detail(at, float(def["feed"]["range"]), "Mushrooms", REACH, unit.look_dir(), fade)
	if def.has("copies"):
		_draw_detail(at, float(def["copies"]["range"]), "Mirror", REACH, unit.look_dir(), fade)
	if def.has("bones"):
		_draw_detail(at, unit.radius + float(def["bones"]["reach"]), "Picks up bones", GUARD, unit.look_dir(), fade)
	if def.has("rescue"):
		_draw_detail(at, float(def["rescue"]["range"]), "Rescue", REACH, unit.look_dir(), fade)
	if def.has("hook"):
		_draw_detail(at, float(def["hook"]["range"]), "Hook", REACH, unit.look_dir(), fade)
	if def.has("hurl"):
		_draw_detail(at, float(def["hurl"]["reach"]), "Picks up", GUARD, unit.look_dir(), fade)
	if def.has("sweep"):
		_draw_detail(at, unit.radius + float(def["range"]), "Sweep", BLAST, unit.facing, fade)
	if def.has("shield_wall"):
		_draw_detail(at, float(def["shield_wall"]["radius"]), "Shield wall", GUARD, unit.look_dir(), fade)
	var on_death: Dictionary = def.get("on_death", {})
	if on_death.has("explode"):
		_draw_detail(at, float(on_death["explode"]["radius"]), "On death", BLAST, unit.look_dir(), fade)
	if on_death.has("bless"):
		_draw_detail(at, float(on_death["bless"]["radius"]), "On death", HOLY, unit.look_dir(), fade)
	var keg := _sim.sides[unit.side].relic("keg_radius")
	if keg > 0.0:
		_draw_detail(at, keg, "Powder keg", BLAST, -unit.look_dir(), fade)


func _draw_detail(at: Vector2, radius: float, text: String, color: Color, facing: int, fade: float) -> void:
	draw_circle(at, radius, Color(color, 0.08 * fade), true, -1.0, true)
	_draw_dashes(at, radius, Color(color, 0.85 * fade), 1.8, 7.0, 5.0)
	_place_label(at, radius, text, color, facing, fade)


func _draw_dashes(at: Vector2, radius: float, color: Color, width: float, dash: float, gap: float) -> void:
	var count := maxi(8, roundi(TAU * radius / (dash + gap)))
	var turn := TAU / count
	for i in count:
		draw_arc(at, radius, turn * i, turn * (i + dash / (dash + gap)), 4, color, width, true)


## Puts the text on the ring, at the first spot that is on the map and clear of the labels before it.
func _place_label(at: Vector2, radius: float, text: String, color: Color, facing: int, fade: float) -> void:
	var extent := ThemeDB.fallback_font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_SIZE)
	for angle: float in LABEL_ANGLES:
		var out := Vector2.from_angle(angle)
		out.x *= facing
		var spot := Rect2(at + out * radius - extent * 0.5, extent)
		if BattleSim.FIELD.encloses(spot) and not _labels.any(func(other: Dictionary) -> bool: return spot.grow(4.0).intersects(other["spot"])):
			_labels.append({"spot": spot, "text": text, "color": Color(color, fade)})
			return


func _draw_labels() -> void:
	var font := ThemeDB.fallback_font
	_label_layer.draw_set_transform(-position)
	for label in _labels:
		var base: Vector2 = label["spot"].position + Vector2(0.0, font.get_ascent(FONT_SIZE))
		var color: Color = label["color"]
		var edge := Palette.INK if color.get_luminance() > 0.5 else Palette.PAPER_LIGHT
		_label_layer.draw_string_outline(font, base, label["text"], HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_SIZE, 6, Color(edge, color.a * 0.9))
		_label_layer.draw_string(font, base, label["text"], HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_SIZE, color)
