extends Node
## Prints every unit on one sheet of paper and cuts out its shape as a thick 3D piece.
## The art is the 2D game's own: UnitShape and the same icons.

const CELL := 256
const COLUMNS := 16
## Radius of a unit on its cell.
const R := 78.0
const BORDER := 9.0
const PAPER := Color(0.95, 0.90, 0.78)
## Thickness of the paper for a unit of radius 1.
const THICKNESS := 0.13

var texture: ImageTexture
var _cells := {}
var _meshes := {}


## Draws all units for both sides. Wait for it before calling `mesh_of`.
func print_units(defs: Dictionary) -> void:
	var count := defs.size() * 2
	var port := SubViewport.new()
	port.size = Vector2i(COLUMNS, ceili(float(count) / COLUMNS)) * CELL
	port.render_target_update_mode = SubViewport.UPDATE_ONCE
	port.disable_3d = true
	add_child(port)
	var sheet := Node2D.new()
	sheet.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	sheet.draw.connect(_draw_sheet.bind(sheet, defs))
	port.add_child(sheet)
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	var image := port.get_texture().get_image()
	image.generate_mipmaps()
	texture = ImageTexture.create_from_image(image)
	port.queue_free()


func _draw_sheet(sheet: Node2D, defs: Dictionary) -> void:
	var index := 0
	for id: String in defs:
		var def: Dictionary = defs[id]
		var shape: String = def.get("shape", "circle")
		for side in 2:
			var cell := Vector2(index % COLUMNS, index / COLUMNS)
			_cells["%s/%d" % [id, side]] = cell
			index += 1
			var middle := (cell + Vector2(0.5, 0.5)) * CELL
			sheet.draw_rect(Rect2(cell * CELL, Vector2(CELL, CELL)), PAPER)
			var color: Color = Palette.SIDE[side]
			var points := _outline(shape)
			for i in points.size():
				points[i] += middle
			sheet.draw_colored_polygon(points, color)
			points.append(points[0])
			sheet.draw_polyline(points, color.darkened(0.55), 6.0, true)
			UnitShape.draw_emblem(sheet, def, middle, R, 1, Color(String(def.get("accent", "#ffffff"))))


static func _outline(shape: String) -> PackedVector2Array:
	if shape != "circle":
		return UnitShape.polygon(shape, Vector2.ZERO, R, 1)
	var points := PackedVector2Array()
	for i in 48:
		points.append(Vector2.from_angle(TAU * i / 48.0) * R)
	return points


## A piece of radius 1 that stands on its lowest point. The back shows the same print seen through the paper,
## so a piece that turns around looks like the mirrored icon in 2D.
func mesh_of(id: String, side: int, def: Dictionary) -> ArrayMesh:
	var key := "%s/%d" % [id, side]
	if _meshes.has(key):
		return _meshes[key]
	var cut := Geometry2D.offset_polygon(_outline(def.get("shape", "circle")), BORDER, Geometry2D.JOIN_ROUND)[0]
	var low := 0.0
	for p in cut:
		low = maxf(low, p.y)
	var cell: Vector2 = _cells[key]
	var sheet := texture.get_size()
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	var half := THICKNESS * 0.5
	var place := func(p: Vector2, z: float) -> Vector3: return Vector3(p.x / R, (low - p.y) / R, z)
	var add := func(p: Vector2, z: float, normal: Vector3, edge: float) -> void:
		tool.set_normal(normal)
		tool.set_color(Color(edge, 0, 0))
		tool.set_uv((cell * CELL + Vector2(CELL, CELL) * 0.5 + p) / sheet)
		tool.add_vertex(place.call(p, z))
	var clockwise := Geometry2D.is_polygon_clockwise(cut)
	for i in cut.size():
		var a := cut[i]
		var b := cut[(i + 1) % cut.size()]
		if clockwise:
			var swap := a
			a = b
			b = swap
		for face: float in [1.0, -1.0]:
			var order := [Vector2.ZERO, a, b] if face > 0.0 else [Vector2.ZERO, b, a]
			for p: Vector2 in order:
				add.call(p, half * face, Vector3(0, 0, face), 0.0)
		var out := (b - a).orthogonal().normalized()
		if out.dot(a + b) < 0.0:
			out = -out
		var normal := Vector3(out.x, -out.y, 0)
		for corner: Array in [[a, half], [a, -half], [b, half], [b, half], [a, -half], [b, -half]]:
			add.call(corner[0], corner[1], normal, 1.0)
	_meshes[key] = tool.commit()
	return _meshes[key]
