extends SceneTree

const NOISE := "res://atmosphere/weathering_noise.tres"
const OUT := "res://../tools/blender/textures/generated/weathering_noise.png"


func _init() -> void:
	var texture: NoiseTexture2D = load(NOISE)
	var image := texture.noise.get_seamless_image(
		texture.width, texture.height, false, false, texture.seamless_blend_skirt, texture.normalize
	)
	image.save_png(ProjectSettings.globalize_path(OUT))
	quit()
