class_name IconLibrary
extends RefCounted
## Unit icons from res://assets/icons/<name>.svg (white on transparent), downsized with mipmaps
## so they stay crisp on small battlefield tokens. Draw with TEXTURE_FILTER_LINEAR_WITH_MIPMAPS.

const ICON_DIR := "res://assets/icons/%s.svg"
const SIZE := 128

static var _cache: Dictionary = {}


static func get_icon(icon_name: String) -> Texture2D:
	if icon_name.is_empty():
		return null
	if _cache.has(icon_name):
		return _cache[icon_name]
	var path := ICON_DIR % icon_name
	var texture: Texture2D = null
	if ResourceLoader.exists(path):
		var source: Texture2D = load(path)
		var image := source.get_image()
		image.resize(SIZE, SIZE, Image.INTERPOLATE_LANCZOS)
		image.generate_mipmaps()
		texture = ImageTexture.create_from_image(image)
	else:
		push_warning("Missing icon: %s" % path)
	_cache[icon_name] = texture
	return texture
