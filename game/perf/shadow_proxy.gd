class_name ShadowProxy
extends RefCounted

const PROXY_META := &"shadow_proxy"
const CASTER_META := &"shadow_by_proxy"
const PROXY_NAME := "ShadowProxy"

static var _meshes := {}
static var _materials := {}


static func apply(root: Node) -> void:
	for geometry: MeshInstance3D in root.find_children("*", "MeshInstance3D", true, false):
		if (
			geometry.cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_ON
			or geometry.mesh == null
			or geometry.has_meta(PROXY_META)
		):
			continue
		var proxy_mesh := _proxy_mesh(geometry.mesh)
		if proxy_mesh == null:
			continue
		var proxy := MeshInstance3D.new()
		proxy.name = PROXY_NAME
		proxy.mesh = proxy_mesh
		proxy.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
		proxy.layers = geometry.layers
		if geometry.skin != null:
			proxy.skin = geometry.skin
			proxy.skeleton = NodePath("../%s" % geometry.skeleton)
		proxy.visibility_range_begin = geometry.visibility_range_begin
		proxy.visibility_range_begin_margin = geometry.visibility_range_begin_margin
		proxy.visibility_range_end = geometry.visibility_range_end
		proxy.visibility_range_end_margin = geometry.visibility_range_end_margin
		proxy.set_meta(PROXY_META, true)
		geometry.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		geometry.set_meta(CASTER_META, true)
		geometry.add_child(proxy)


static func is_proxy(geometry: GeometryInstance3D) -> bool:
	return geometry.has_meta(PROXY_META)


static func casts_by_proxy(geometry: GeometryInstance3D) -> bool:
	return geometry.has_meta(CASTER_META)


static func _proxy_mesh(mesh: Mesh) -> ArrayMesh:
	if _meshes.has(mesh):
		return _meshes[mesh]
	var by_cull := {}
	var kept: Array[int] = []
	for i in mesh.get_surface_count():
		var base := mesh.surface_get_material(i) as BaseMaterial3D
		if base != null and base.transparency == BaseMaterial3D.TRANSPARENCY_ALPHA:
			continue
		if base == null or base.transparency != BaseMaterial3D.TRANSPARENCY_DISABLED:
			kept.append(i)
			continue
		if not by_cull.has(base.cull_mode):
			by_cull[base.cull_mode] = []
		by_cull[base.cull_mode].append(i)
	var merged := 0
	for surfaces: Array in by_cull.values():
		merged += surfaces.size()
	var proxy: ArrayMesh = null
	if merged > by_cull.size():
		proxy = ArrayMesh.new()
		for cull: BaseMaterial3D.CullMode in by_cull:
			_add_merged(proxy, mesh, by_cull[cull], cull)
		for i in kept:
			_add_kept(proxy, mesh, i)
	_meshes[mesh] = proxy
	return proxy


static func _add_kept(proxy: ArrayMesh, mesh: Mesh, surface: int) -> void:
	var flags: int = mesh.surface_get_format(surface) & Mesh.ARRAY_FLAG_USE_8_BONE_WEIGHTS
	proxy.add_surface_from_arrays(
		Mesh.PRIMITIVE_TRIANGLES, mesh.surface_get_arrays(surface), [], {}, flags
	)
	proxy.surface_set_material(proxy.get_surface_count() - 1, mesh.surface_get_material(surface))


static func _add_merged(
	proxy: ArrayMesh, mesh: Mesh, surfaces: Array, cull: BaseMaterial3D.CullMode
) -> void:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i: int in surfaces:
		var flags: int = mesh.surface_get_format(i) & Mesh.ARRAY_FLAG_USE_8_BONE_WEIGHTS
		if flags:
			tool.set_skin_weight_count(SurfaceTool.SKIN_8_WEIGHTS)
		var source := mesh.surface_get_arrays(i)
		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = source[Mesh.ARRAY_VERTEX]
		arrays[Mesh.ARRAY_INDEX] = source[Mesh.ARRAY_INDEX]
		arrays[Mesh.ARRAY_BONES] = source[Mesh.ARRAY_BONES]
		arrays[Mesh.ARRAY_WEIGHTS] = source[Mesh.ARRAY_WEIGHTS]
		var positions := ArrayMesh.new()
		positions.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays, [], {}, flags)
		tool.append_from(positions, 0, Transform3D.IDENTITY)
	tool.set_material(_material(cull))
	tool.commit(proxy)


static func _material(cull: BaseMaterial3D.CullMode) -> StandardMaterial3D:
	if not _materials.has(cull):
		var material := StandardMaterial3D.new()
		material.cull_mode = cull
		_materials[cull] = material
	return _materials[cull]
