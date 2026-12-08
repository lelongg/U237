class_name MinigameArt
extends RefCounted

const WOOD := preload("res://assets/textures/rough_wood_diff.jpg")
const PLANKS := preload("res://assets/textures/weathered_planks_diff.jpg")
const DARK_PLANKS := preload("res://assets/textures/dark_planks_diff.jpg")
const COBBLES := preload("res://assets/textures/cobblestone_floor_001_diff.jpg")
const WALL := preload("res://assets/textures/castle_wall_slates_diff.jpg")
const PLASTER := preload("res://assets/textures/damaged_plaster_diff.jpg")
const IRON := preload("res://assets/textures/rusty_metal_02_diff.jpg")
const ROCK := preload("res://assets/textures/dark_rock_diff.jpg")
const BARK := preload("res://assets/textures/bark_brown_01_diff.jpg")
const CLOTH := preload("res://assets/textures/hessian_230_diff.jpg")
const CANDLE := Color(1.0, 0.72, 0.38)
const LUEUR := Color(0.62, 0.84, 1.0)
const SHADOW := Color(0.02, 0.015, 0.01)
const INK := Color(0.97, 0.92, 0.82)
const BACKDROP_VALUE := 0.34
const BACKDROP_DETAIL := 0.55
const MEAN_VALUE := {
	"rough_wood": 0.39,
	"weathered_planks": 0.28,
	"dark_planks": 0.37,
	"cobblestone_floor_001": 0.46,
	"castle_wall_slates": 0.5,
	"damaged_plaster": 0.52,
	"rusty_metal_02": 0.57,
	"dark_rock": 0.11,
	"bark_brown_01": 0.37,
	"hessian_230": 0.48,
}

static var _vignette: GradientTexture2D
static var _glow: GradientTexture2D


static func tile(
	canvas: CanvasItem, rect: Rect2, texture: Texture2D, tint := Color.WHITE, texel := 2.0
) -> void:
	var tex_size := texture.get_size()
	var y := 0.0
	while y < rect.size.y:
		var v := fposmod(y * texel, tex_size.y)
		var h := minf((tex_size.y - v) / texel, rect.size.y - y)
		var x := 0.0
		while x < rect.size.x:
			var u := fposmod(x * texel, tex_size.x)
			var w := minf((tex_size.x - u) / texel, rect.size.x - x)
			canvas.draw_texture_rect_region(
				texture,
				Rect2(rect.position + Vector2(x, y), Vector2(w, h)),
				Rect2(u, v, w * texel, h * texel),
				tint
			)
			x += w
		y += h


static func backdrop(
	canvas: CanvasItem, rect: Rect2, texture: Texture2D, tint := Color.WHITE, texel := 2.0
) -> void:
	var value := maxf(tint.get_luminance(), 0.01)
	var flat := _scaled(tint, BACKDROP_VALUE / value)
	canvas.draw_rect(rect, flat)
	var name := texture.resource_path.get_file().get_basename().trim_suffix("_diff")
	var mean: float = MEAN_VALUE.get(name, 0.4)
	var lifted := _scaled(tint, BACKDROP_VALUE / (value * mean))
	lifted.a = BACKDROP_DETAIL
	tile(canvas, rect, texture, lifted, texel)


static func _scaled(color: Color, gain: float) -> Color:
	return Color(minf(color.r * gain, 1.0), minf(color.g * gain, 1.0), minf(color.b * gain, 1.0))


static func polygon(
	canvas: CanvasItem, points: PackedVector2Array, texture: Texture2D, tint := Color.WHITE
) -> void:
	var bounds := Rect2(points[0], Vector2.ZERO)
	for p in points:
		bounds = bounds.expand(p)
	var span := maxf(maxf(bounds.size.x, bounds.size.y), texture.get_width() / 2.0)
	var uvs := PackedVector2Array()
	for p in points:
		uvs.append((p - bounds.position) / span)
	canvas.draw_polygon(points, PackedColorArray([tint]), uvs, texture)


static func shade(canvas: CanvasItem, size: Vector2, light: Vector2, radius: float) -> void:
	canvas.draw_texture_rect(
		_glow_texture(),
		Rect2(light - Vector2.ONE * radius, Vector2.ONE * radius * 2),
		false,
		Color(CANDLE, 0.45)
	)
	vignette(canvas, size)


static func vignette(canvas: CanvasItem, size: Vector2) -> void:
	canvas.draw_texture_rect(_vignette_texture(), Rect2(Vector2.ZERO, size), false)


static func glow(canvas: CanvasItem, center: Vector2, radius: float, color: Color) -> void:
	canvas.draw_texture_rect(
		_glow_texture(),
		Rect2(center - Vector2.ONE * radius, Vector2.ONE * radius * 2),
		false,
		color
	)


static func caption(
	canvas: CanvasItem, at: Vector2, width: float, text: String, size := 18
) -> void:
	var font := ThemeDB.fallback_font
	if canvas is Control:
		font = (canvas as Control).get_theme_default_font()
	canvas.draw_string_outline(font, at, text, HORIZONTAL_ALIGNMENT_CENTER, width, size, 6, SHADOW)
	canvas.draw_string(font, at, text, HORIZONTAL_ALIGNMENT_CENTER, width, size, INK)


static func _vignette_texture() -> GradientTexture2D:
	if _vignette == null:
		_vignette = _radial(Color(0, 0, 0, 0), Color(0, 0, 0, 0.45), 0.55)
	return _vignette


static func _glow_texture() -> GradientTexture2D:
	if _glow == null:
		_glow = _radial(Color.WHITE, Color(1, 1, 1, 0), 0.0)
	return _glow


static func _radial(inner: Color, outer: Color, start: float) -> GradientTexture2D:
	var gradient := Gradient.new()
	gradient.set_color(0, inner)
	gradient.set_offset(0, start)
	gradient.set_color(1, outer)
	var texture := GradientTexture2D.new()
	texture.gradient = gradient
	texture.fill = GradientTexture2D.FILL_RADIAL
	texture.fill_from = Vector2(0.5, 0.5)
	texture.fill_to = Vector2(1.0, 0.5)
	texture.width = 256
	texture.height = 256
	return texture
