extends Node3D
## A test of the battle as a 3D table with paper cutouts. It is not part of the game.
## The normal 2D BattleView runs underneath and this only shows its battle in another way, so Tab can switch
## between the two looks in the middle of the same fight.
## Debug args: --fight=1|2 --view=2d --pitch=degrees --shot=folder/name --shot-at=seconds,seconds --fullscreen=1

const MapInk := preload("res://experiments/table3d/map_ink.gd")
const Overlay := preload("res://experiments/table3d/overlay.gd")
const PaperArt := preload("res://experiments/table3d/paper_art.gd")
const PaperUnit := preload("res://experiments/table3d/paper_unit.gd")
const GROUND := preload("res://view/battlefield.gdshader")
const TABLETOP := preload("res://experiments/table3d/tabletop.gdshader")
## Table units per 2D pixel.
const SCALE := 0.01
const MIDDLE := Vector2(640, 380)
## The painted part of the table, in 2D pixels. Larger than the 2D screen, since the camera sees further.
const PAINTED := Rect2(-640, -340, 2560, 1440)
const PAINT_SIZE := Vector2i(4096, 2304)
const CANDLES := [Vector3(-5.6, 0, -2.95), Vector3(5.6, 0, -2.95)]
const CANDLE_HEIGHT := 1.0
## The 3D picture is at most this many pixels high and is stretched on larger screens, to keep it quick.
const MAX_HEIGHT := 900.0
const REPLAY_DELAY := 5.0
const HINT := "Tab  2D or 3D     1  dragon     2  big melee     Up / Down  camera angle     Wheel  zoom     Space  pause     Esc  quit"
const FIGHTS := [
	{
		"name": "Ashwing", "seed": 5, "energy": 7.0, "regen": 1.6,
		"player": ["shieldbearer", "archer", "swordsman", "cleric", "pikeman", "frost_mage", "berserker", "veteran", "hunter", "cavalry", "banner_bearer", "militia"],
		"enemy": ["ashwing", "orc_grunt", "orc_thrower", "dragon_egg", "orc_grunt", "dragon_egg", "orc_shaman"],
	},
	{
		"name": "The Warlord", "seed": 11, "energy": 10.0, "regen": 5.0,
		"player": ["shieldbearer", "swordsman", "militia", "archer", "archer", "phalanx", "pikeman", "berserker", "veteran", "cleric", "militia", "swordsman", "banner_bearer", "hunter", "bombardier", "swordsman", "militia", "necromancer"],
		"enemy": ["orc_grunt", "orc_grunt", "goblin_pack", "orc_brute", "orc_thrower", "orc_warlord", "orc_grunt", "goblin_pack", "orc_raider", "orc_shaman", "orc_thrower", "orc_grunt", "troll", "goblin_pack", "orc_grunt", "orc_brute"],
	},
]

var _data: Dictionary
var _fight := 0
var _battle: BattleView
var _pieces := {}
var _shots := {}
var _art := PaperArt.new()
var _camera := Camera3D.new()
var _overlay := Overlay.new()
var _screen := CanvasLayer.new()
var _table_paint := ShaderMaterial.new()
var _lights: Array[OmniLight3D] = []
var _flames: Array[Node3D] = []
var _things: Array[Node3D] = []
var _boss_name := Label3D.new()
var _boss_age := 99.0
var _pitch := 57.0
var _zoom := 1.0
var _sway := Vector2.ZERO
var _shake := 0.0
var _time := 0.0
var _over := 0.0
var _last_tick := 0
var _flat := false
var _still := false
var _shot_times: Array = []


static func on_map(p: Vector2, height := 0.0) -> Vector3:
	return Vector3((p.x - MIDDLE.x) * SCALE, height, (p.y - MIDDLE.y) * SCALE)


func _ready() -> void:
	UiKit.use_default_font()
	var args := Args.parse()
	RenderingServer.set_default_clear_color(Color.BLACK)
	_data = GameData.load_data()
	# Weaker than in the game, so that it takes flight before long.
	_data["units"]["ashwing"]["hp"] = 400
	_pitch = float(args.get("pitch", "57"))
	_flat = args.get("view", "") == "2d"
	_fight = clampi(int(args.get("fight", "1")) - 1, 0, FIGHTS.size() - 1)
	if args.has("shot"):
		_still = true
		if not args.has("fullscreen"):
			get_window().mode = Window.MODE_WINDOWED
			get_window().size = Vector2i(1280, 720)
		_shot_times = Array(String(args.get("shot-at", "10")).split_floats(","))
	get_viewport().msaa_3d = Viewport.MSAA_4X
	get_viewport().positional_shadow_atlas_size = 2048
	set_process(false)
	add_child(_art)
	await _art.print_units(_data["units"])
	await _build_table()
	_build_light()
	_build_screen()
	_start(_fight)
	set_process(true)
	if args.has("shot"):
		_take_shots(args["shot"])


# --- The table ---

func _build_table() -> void:
	var port := SubViewport.new()
	port.size = PAINT_SIZE
	port.size_2d_override = Vector2i(PAINTED.size)
	port.size_2d_override_stretch = true
	port.disable_3d = true
	port.render_target_update_mode = SubViewport.UPDATE_ONCE
	add_child(port)
	# The 2D shader paints exactly one screen, so this one gets a wider view of the same table.
	var shader := Shader.new()
	var line := "vec2 p = UV * vec2(1280.0, 720.0);"
	assert(line in GROUND.code)
	shader.code = GROUND.code.replace(line, "vec2 p = UV * vec2(%.1f, %.1f) + vec2(%.1f, %.1f);" % [PAINTED.size.x, PAINTED.size.y, PAINTED.position.x, PAINTED.position.y])
	var paint := ShaderMaterial.new()
	paint.shader = shader
	paint.set_shader_parameter("field_center", BattleSim.FIELD.get_center())
	paint.set_shader_parameter("field_half", BattleSim.FIELD.size * 0.5)
	paint.set_shader_parameter("side_a", Palette.SIDE[0])
	paint.set_shader_parameter("side_b", Palette.SIDE[1])
	var ground := ColorRect.new()
	ground.size = PAINTED.size
	ground.material = paint
	port.add_child(ground)
	var ink := MapInk.new()
	ink.rng.seed = 3
	ink.position = -PAINTED.position
	port.add_child(ink)
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	var image := port.get_texture().get_image()
	image.generate_mipmaps()
	port.queue_free()
	_table_paint.shader = TABLETOP
	_table_paint.set_shader_parameter("ground", ImageTexture.create_from_image(image))
	_table_paint.set_shader_parameter("marks_from", -PAINTED.position / PAINTED.size)
	_table_paint.set_shader_parameter("marks_to", (Vector2(1280, 720) - PAINTED.position) / PAINTED.size)
	var plane := PlaneMesh.new()
	plane.size = PAINTED.size * SCALE
	_add_mesh(self, plane, _table_paint, on_map(PAINTED.get_center()))
	for at: Vector3 in CANDLES:
		_add_candle(at)


func _add_mesh(parent: Node3D, mesh: Mesh, material: Material, at := Vector3.ZERO) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.material_override = material
	node.position = at
	parent.add_child(node)
	return node


static func _plain(color: Color, roughness := 0.8, metallic := 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.roughness = roughness
	m.metallic = metallic
	m.disable_receive_shadows = true
	return m


static func _tube(bottom: float, top: float, height: float) -> CylinderMesh:
	var mesh := CylinderMesh.new()
	mesh.bottom_radius = bottom
	mesh.top_radius = top
	mesh.height = height
	mesh.radial_segments = 32
	return mesh


func _add_candle(at: Vector3) -> void:
	var brass := _plain(Color(0.62, 0.45, 0.2), 0.4, 0.5)
	var wax := _plain(Color(0.88, 0.80, 0.64))
	wax.emission_enabled = true
	wax.emission = Color(0.9, 0.45, 0.15)
	wax.emission_energy_multiplier = 0.25
	var candle := Node3D.new()
	candle.position = at
	add_child(candle)
	var solid: Array[MeshInstance3D] = [
		_add_mesh(candle, _tube(0.3, 0.27, 0.05), brass, Vector3(0, 0.025, 0)),
		_add_mesh(candle, _tube(0.13, 0.12, 0.14), brass, Vector3(0, 0.1, 0)),
		_add_mesh(candle, _tube(0.105, 0.095, CANDLE_HEIGHT - 0.1), wax, Vector3(0, CANDLE_HEIGHT * 0.5 + 0.05, 0)),
	]
	for part in solid:
		# Its own light sits right above it and would throw a huge shadow around its foot.
		part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var flame := Node3D.new()
	flame.position.y = CANDLE_HEIGHT + 0.04
	candle.add_child(flame)
	for layer: Array in [[0.1, 0.42, Color(1.0, 0.5, 0.1)], [0.055, 0.26, Color(1.0, 0.86, 0.4)]]:
		var glow := StandardMaterial3D.new()
		glow.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		glow.albedo_color = layer[2]
		glow.render_priority = 1 if layer[0] < 0.06 else 0
		glow.no_depth_test = layer[0] < 0.06
		glow.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		var part := _add_mesh(flame, _tube(layer[0], 0.004, layer[1]), glow, Vector3(0, layer[1] * 0.5 + 0.02, 0))
		part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var ball := SphereMesh.new()
		ball.radius = layer[0]
		ball.height = layer[0] * 2.0
		var foot := _add_mesh(flame, ball, glow, Vector3(0, 0.02, 0))
		foot.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_flames.append(flame)
	var halo := Sprite3D.new()
	halo.texture = _soft_dot(Color(1.0, 0.55, 0.2, 0.9))
	halo.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	halo.pixel_size = 0.02
	halo.position.y = 0.12
	flame.add_child(halo)
	var light := OmniLight3D.new()
	light.position = at + Vector3(0, CANDLE_HEIGHT + 0.75, 0)
	light.light_color = Color(1.0, 0.72, 0.45)
	light.omni_range = 11.0
	light.omni_attenuation = 1.0
	light.shadow_enabled = true
	light.shadow_blur = 1.5
	light.shadow_bias = 0.05
	light.shadow_normal_bias = 1.0
	add_child(light)
	_lights.append(light)


static func _soft_dot(color: Color) -> GradientTexture2D:
	var gradient := Gradient.new()
	gradient.set_color(0, color)
	gradient.set_color(1, Color(color, 0.0))
	gradient.add_point(0.35, Color(color, color.a * 0.3))
	var dot := GradientTexture2D.new()
	dot.gradient = gradient
	dot.fill = GradientTexture2D.FILL_RADIAL
	dot.fill_from = Vector2(0.5, 0.5)
	dot.fill_to = Vector2(1.0, 0.5)
	dot.width = 128
	dot.height = 128
	return dot


func _build_light() -> void:
	var air := Environment.new()
	air.background_mode = Environment.BG_COLOR
	air.background_color = Color(0.02, 0.015, 0.02)
	air.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	air.ambient_light_color = Color(0.55, 0.55, 0.75)
	air.ambient_light_energy = 0.45
	air.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	var world := WorldEnvironment.new()
	world.environment = air
	add_child(world)
	# A lamp above the table, out of sight, so that the middle of the map stays easy to read.
	var lamp := SpotLight3D.new()
	add_child(lamp)
	lamp.look_at_from_position(Vector3(-2.5, 9.0, 3.5), Vector3(0, 0, -0.2))
	lamp.spot_range = 16.0
	lamp.spot_angle = 48.0
	lamp.spot_angle_attenuation = 0.7
	lamp.spot_attenuation = 0.4
	lamp.light_color = Color(1.0, 0.93, 0.82)
	lamp.light_energy = 2.2
	lamp.shadow_enabled = true
	lamp.shadow_blur = 1.2
	lamp.shadow_bias = 0.03
	lamp.shadow_normal_bias = 1.0
	_camera.fov = 24.0
	add_child(_camera)
	_boss_name.font = UiKit.heading_font
	_boss_name.font_size = 200
	_boss_name.outline_size = 0
	_boss_name.pixel_size = 0.0065
	_boss_name.rotation.x = -PI * 0.5
	_boss_name.position = Vector3(0, 0.012, 0)
	_boss_name.modulate = Color(0, 0, 0, 0)
	add_child(_boss_name)


func _build_screen() -> void:
	add_child(_screen)
	var shade := TextureRect.new()
	var fade := Gradient.new()
	fade.set_color(0, Color(0, 0, 0, 0))
	fade.set_color(1, Color(0.01, 0.0, 0.02, 0.5))
	fade.set_offset(0, 0.6)
	var fill := GradientTexture2D.new()
	fill.gradient = fade
	fill.fill = GradientTexture2D.FILL_RADIAL
	fill.fill_from = Vector2(0.5, 0.5)
	fill.fill_to = Vector2(1.12, 0.5)
	shade.texture = fill
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_screen.add_child(shade)
	_overlay.camera = _camera
	_overlay.pieces = _pieces
	_overlay.hint = "" if _still else HINT
	_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_screen.add_child(_overlay)


## The coins and dice lie where the 2D table has them, and jump when they do.
func _build_things() -> void:
	for thing in _things:
		thing.queue_free()
	_things.clear()
	for piece in _battle._table._pieces:
		var thing := Node3D.new()
		add_child(thing)
		_things.append(thing)
		if not piece.is_die:
			_add_mesh(thing, _tube(0.1, 0.1, 0.025), _plain(Color(0.85, 0.62, 0.22), 0.35, 0.6), Vector3(0, 0.0125, 0))
			_add_mesh(thing, _tube(0.07, 0.07, 0.004), _plain(Color(0.6, 0.42, 0.14), 0.4, 0.6), Vector3(0, 0.026, 0))
			continue
		var cube := BoxMesh.new()
		cube.size = Vector3.ONE * 0.22
		_add_mesh(thing, cube, _plain(Color(0.86, 0.80, 0.68), 0.5), Vector3(0, 0.11, 0))
		var ink := _plain(Palette.INK)
		for spot: Vector2 in [Vector2.ZERO, Vector2(-0.06, -0.06), Vector2(0.06, 0.06), Vector2(0.06, -0.06), Vector2(-0.06, 0.06)]:
			_add_mesh(thing, _tube(0.02, 0.02, 0.004), ink, Vector3(spot.x, 0.221, spot.y))
			if absf(spot.x + spot.y) < 0.01:
				var front := _add_mesh(thing, _tube(0.02, 0.02, 0.004), ink, Vector3(spot.x, 0.11 + spot.y, 0.111))
				front.rotation.x = PI * 0.5


# --- The battle ---

func _start(fight: int) -> void:
	_fight = fight
	for uid: int in _pieces:
		_pieces[uid].queue_free()
	_pieces.clear()
	for shot: Object in _shots:
		_shots[shot]["node"].queue_free()
	_shots.clear()
	_overlay.clear()
	if _battle:
		_battle.queue_free()
	_over = 0.0
	_last_tick = 0
	_boss_age = 99.0
	var plan: Dictionary = FIGHTS[fight]
	_battle = BattleView.new().setup(_data, plan["player"], plan["enemy"], plan["seed"], 1.0, plan["name"])
	add_child(_battle)
	# Only for this test: both armies arrive quickly, so there is soon something to look at.
	for side in _battle._sim.sides:
		side.energy = plan["energy"]
		side.regen = plan["regen"]
	_battle._fx.thumped.connect(_on_thump)
	_battle._fx.boss_arrived.connect(_on_boss)
	_battle._entrance.landed.connect(func(at: Vector2) -> void: _on_thump(at, 1.0, 900.0))
	_battle.finished.connect(func(_winner: int, _value: int) -> void: _start(_fight))
	_build_things()
	_table_paint.set_shader_parameter("marks", _battle._table.get_parent().get_child(1).texture)
	_show_side()


## Shows either the 2D battle or the 3D table.
func _show_side() -> void:
	_battle.visible = _flat
	_battle._hud.visible = _flat
	_screen.visible = not _flat
	get_viewport().disable_3d = _flat
	# In 3D the coins and dice are objects, so they must not also be painted on the table.
	_battle._table.pieces.visible = _flat
	_battle._table.changed.emit()


func _unhandled_input(event: InputEvent) -> void:
	var wheel := event as InputEventMouseButton
	if wheel and wheel.pressed and wheel.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
		_zoom = clampf(_zoom * (0.93 if wheel.button_index == MOUSE_BUTTON_WHEEL_UP else 1.07), 0.4, 1.15)
	var key := event as InputEventKey
	if key == null or not key.pressed or _battle == null:
		return
	match key.keycode:
		KEY_UP:
			_pitch = minf(80.0, _pitch + 2.0)
		KEY_DOWN:
			_pitch = maxf(36.0, _pitch - 2.0)
	if key.echo:
		return
	match key.keycode:
		KEY_TAB:
			_flat = not _flat
			_show_side()
		KEY_1:
			_start(0)
		KEY_2:
			_start(1)
		KEY_SPACE:
			var paused := _battle.process_mode == Node.PROCESS_MODE_DISABLED
			_battle.process_mode = Node.PROCESS_MODE_INHERIT if paused else Node.PROCESS_MODE_DISABLED
		KEY_ESCAPE:
			get_tree().quit()


func _process(delta: float) -> void:
	delta = minf(delta, 0.1)
	_time += delta
	get_viewport().scaling_3d_scale = minf(1.0, MAX_HEIGHT / get_window().size.y)
	_place_camera(delta)
	_burn_candles()
	var paused := _battle.process_mode == Node.PROCESS_MODE_DISABLED
	if paused:
		return
	var sim := _battle._sim
	if sim.is_finished() and not _flat:
		_over += delta
		if _over > REPLAY_DELAY:
			_start((_fight + 1) % FIGHTS.size())
			return
	# Hit-stops freeze the 2D battle, and the paper with it.
	var step := 0.0 if _battle._stop_left > 0.0 and _battle._stop_delay <= 0.0 else delta * _battle._speed
	_sync_pieces(sim, step)
	_sync_shots(sim)
	for effect in sim.effects:
		if int(effect["tick"]) > _last_tick:
			_show_effect(effect)
	_last_tick = sim.tick
	_sync_things()
	_boss_age += delta
	var shown := clampf((_boss_age - 0.5) / 0.35, 0.0, 1.0) * clampf((3.6 - _boss_age) / 1.0, 0.0, 1.0)
	_boss_name.modulate.a = 0.75 * shown


func _sync_pieces(sim: BattleSim, delta: float) -> void:
	for u in sim.units:
		if _pieces.has(u.uid):
			continue
		var piece := PaperUnit.new()
		piece.setup(u, _art.mesh_of(u.def_id, u.side, u.def), _art.texture)
		add_child(piece)
		_pieces[u.uid] = piece
	for uid: int in _pieces.keys():
		var piece: PaperUnit = _pieces[uid]
		var was_alive: bool = piece._death == 0.0
		piece.cheering = sim.is_finished() and piece.unit.side == sim.winner
		if piece._last_hurt != piece.unit.hurt_count:
			_scraps(piece.position + Vector3(0, 0.3, 0), Palette.SIDE[piece.unit.side], 5, 1.6, 0.05)
		piece.sync(_battle._alpha(), delta)
		if was_alive and piece._death > 0.0:
			_scraps(piece.position + Vector3(0, 0.15, 0), PaperArt.PAPER, 12, 2.0, 0.07)
		if piece.gone:
			piece.queue_free()
			_pieces.erase(uid)


func _sync_shots(sim: BattleSim) -> void:
	var flying := {}
	for p in sim.projectiles:
		if p.done:
			continue
		flying[p] = true
		if not _shots.has(p):
			var kind: String = p.source.def.get("projectile", "arrow") if p.source else "arrow"
			_shots[p] = {"node": _make_shot(kind), "from": p.pos, "last": Vector3.ZERO}
		var shot: Dictionary = _shots[p]
		var at := p.prev_pos.lerp(p.pos, _battle._alpha())
		var gone: float = at.distance_to(shot["from"])
		var left: float = at.distance_to(p.target.pos) if p.target else 0.0
		var height := 0.28 + sin(PI * gone / maxf(1.0, gone + left)) * (gone + left) * SCALE * 0.16
		var node: Node3D = shot["node"]
		var spot := on_map(at, height)
		if shot["last"] != Vector3.ZERO and spot.distance_to(shot["last"]) > 0.001:
			node.look_at_from_position(spot, spot + spot - shot["last"])
		node.position = spot
		shot["last"] = spot
	for p: Object in _shots.keys():
		if not flying.has(p):
			_shots[p]["node"].queue_free()
			_shots.erase(p)


func _make_shot(kind: String) -> Node3D:
	var node := Node3D.new()
	add_child(node)
	if kind in ["arrow", "spear", "bolt"]:
		var shaft := BoxMesh.new()
		shaft.size = Vector3(0.025, 0.025, 0.34 if kind == "arrow" else 0.46)
		_add_mesh(node, shaft, _plain(Color(0.9, 0.78, 0.55)))
		var tip := _add_mesh(node, _tube(0.04, 0.0, 0.1), _plain(Palette.STEEL), Vector3(0, 0, -shaft.size.z * 0.5))
		tip.rotation.x = -PI * 0.5
		return node
	var color: Color = {"bomb": Color(0.12, 0.1, 0.1), "frost": UnitView.CHILL, "poison": UnitView.VENOM, "fire": Palette.EXPLOSION}.get(kind, Palette.ENERGY)
	var ball := SphereMesh.new()
	ball.radius = 0.08
	ball.height = 0.16
	var paint := _plain(color)
	if kind != "bomb":
		paint.emission_enabled = true
		paint.emission = color
	_add_mesh(node, ball, paint)
	return node


func _sync_things() -> void:
	var pieces: Array = _battle._table._pieces
	for i in _things.size():
		var piece: Object = pieces[i]
		_things[i].position = on_map(piece.pos, piece.lift * SCALE)
		_things[i].rotation = Vector3(piece.turn, -piece.angle, 0)


# --- Effects ---

func _show_effect(effect: Dictionary) -> void:
	var at := on_map(effect["pos"], 0.2)
	var radius := float(effect["radius"]) * SCALE
	match effect["kind"]:
		"explosion", "splash":
			_scraps(at, Palette.EXPLOSION, 26, 2.0 + radius * 3.0, 0.1)
			_flash(at, Palette.EXPLOSION, 2.2)
		"slam":
			_scraps(at, Palette.PAPER_DARK, 40, 4.5, 0.1)
		"breath":
			var dir: Vector2 = effect["dir"]
			var heading := Vector3(dir.x, 0.05, dir.y)
			for color: Color in [Color(1.0, 0.45, 0.1), Color(1.0, 0.75, 0.25), Color(1.0, 0.95, 0.7)]:
				var fire := _scraps(at + Vector3(0, 0.3, 0), color, 45, radius * 1.9, 0.13, heading, rad_to_deg(float(effect["angle"])) * 0.5)
				fire.gravity = Vector3(0, 0.6, 0)
			_flash(at + heading * radius * 0.5, Color(1.0, 0.5, 0.15), 4.0)
		"bless", "shield", "grow", "energy", "rally":
			_scraps(at, Palette.CREAM, 6, 1.2, 0.05)


## A puff of small paper scraps.
func _scraps(at: Vector3, color: Color, count: int, speed: float, size: float, heading := Vector3.UP, spread := 75.0) -> CPUParticles3D:
	var puff := CPUParticles3D.new()
	var bit := QuadMesh.new()
	bit.size = Vector2(size, size)
	var paint := StandardMaterial3D.new()
	paint.albedo_color = Color.WHITE
	paint.vertex_color_use_as_albedo = true
	paint.cull_mode = BaseMaterial3D.CULL_DISABLED
	paint.emission_enabled = true
	paint.emission = color * 0.35
	bit.material = paint
	puff.mesh = bit
	puff.color = color
	puff.amount = count
	puff.lifetime = 0.65
	puff.one_shot = true
	puff.explosiveness = 0.95
	puff.direction = heading
	puff.spread = spread
	puff.initial_velocity_min = speed * 0.4
	puff.initial_velocity_max = speed
	puff.gravity = Vector3(0, -5.0, 0)
	puff.particle_flag_rotate_y = true
	puff.angle_min = -180.0
	puff.angle_max = 180.0
	puff.angular_velocity_min = -400.0
	puff.angular_velocity_max = 400.0
	puff.scale_amount_min = 0.5
	var shrink := Curve.new()
	shrink.add_point(Vector2(0, 1))
	shrink.add_point(Vector2(0.6, 0.9))
	shrink.add_point(Vector2(1, 0))
	puff.scale_amount_curve = shrink
	puff.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	puff.position = at
	add_child(puff)
	puff.emitting = true
	puff.finished.connect(puff.queue_free)
	return puff


func _flash(at: Vector3, color: Color, energy: float) -> void:
	var light := OmniLight3D.new()
	light.light_color = color
	light.light_energy = energy
	light.omni_range = 4.0
	light.position = at + Vector3(0, 0.6, 0)
	add_child(light)
	var tween := create_tween()
	tween.tween_property(light, "light_energy", 0.0, 0.45)
	tween.tween_callback(light.queue_free)


func _on_thump(at: Vector2, strength: float, reach: float) -> void:
	_shake = maxf(_shake, strength)
	for uid: int in _pieces:
		var piece: PaperUnit = _pieces[uid]
		piece.jolt(strength * (1.0 - piece.unit.pos.distance_to(at) / reach))
	if strength >= 0.9:
		_scraps(on_map(at, 0.1), Palette.PAPER_DARK, 34, 4.0, 0.09, Vector3.UP, 85.0)


func _on_boss(u: SimUnit) -> void:
	_boss_name.text = u.def["name"]
	_boss_name.modulate = Color(Palette.INK.lerp(Palette.SIDE[u.side], 0.22), 0.0)
	_boss_age = 0.0


func _burn_candles() -> void:
	for i in _flames.size():
		var burn: float = _battle._table._burn(i)
		_flames[i].scale = Vector3(0.9 + 0.1 * burn, 0.3 + 0.7 * burn, 0.9 + 0.1 * burn)
		_flames[i].rotation.z = sin(_time * 1.9 + i * 2.0) * 0.06 + sin(_time * 5.3 + i) * 0.04
		_lights[i].light_energy = 4.0 * burn


func _place_camera(delta: float) -> void:
	# The view follows the mouse a little, which shows the depth.
	var wanted := Vector2.ZERO
	if not _still:
		wanted = (get_viewport().get_mouse_position() / Vector2(1280, 720) - Vector2(0.5, 0.5)).clampf(-0.5, 0.5)
	_sway = _sway.lerp(wanted, 1.0 - exp(-3.0 * delta))
	_shake = maxf(0.0, _shake - delta * 3.0)
	var pitch := deg_to_rad(_pitch + _sway.y * 4.0)
	var turn := _sway.x * 0.16
	var distance := 16.4 * _zoom
	var aim := Vector3(_sway.x * 6.0 * (1.0 - minf(1.0, _zoom)), 0, 0.1)
	var from := Vector3(sin(turn) * cos(pitch), sin(pitch), cos(turn) * cos(pitch)) * distance
	var jitter := Vector3(sin(_time * 71.0), sin(_time * 83.0), 0) * 0.05 * _shake * _shake
	_camera.look_at_from_position(aim + from + jitter, aim + jitter)


# --- Pictures ---

func _take_shots(path: String) -> void:
	for i in _shot_times.size():
		while _battle._sim.elapsed() < float(_shot_times[i]) and not _battle._sim.is_finished():
			# Hurries through the wait, and slows down in time for the picture to look normal.
			_battle._speed = 5.0 if not OS.has_feature("movie") and float(_shot_times[i]) - _battle._sim.elapsed() > 1.2 else 1.0
			await get_tree().process_frame
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png("%s-%d.png" % [path, i + 1])
	# Speed over two seconds of normal play, without waiting for the monitor.
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	_battle._speed = 1.0
	var frames := 0
	var from := Time.get_ticks_msec()
	while Time.get_ticks_msec() - from < 2000:
		await get_tree().process_frame
		frames += 1
	print(RenderingServer.get_video_adapter_name(), get_window().size)
	print("fps %d, %d draw calls, %d pieces" % [frames / 2, RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME), _pieces.size()])
	get_tree().quit()
