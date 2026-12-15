extends Node2D
# Ambient depth FX for a map: two parallax haze layers moving at different
# rates, a budgeted ambient particle field and a few point lights.
#
# Every texture is generated once and cached in static vars (no per-frame
# Texture2D/ShaderMaterial creation). Particle count is capped by
# AMBIENT_PARTICLE_BUDGET and split across a few point emitters, because
# GPUParticles2D in Godot 4.7 emits from the node origin (no box emitter).

const AMBIENT_PARTICLE_BUDGET := 24
const EMITTER_COUNT := 3
const PARALLAX_FAR := 0.25
const PARALLAX_NEAR := 0.5

static var _cloud_tex: Texture2D
static var _dot_tex: Texture2D
static var _light_tex: Texture2D

var _layers := []  # [{ "node": Node2D, "factor": float }]
var _camera: Camera2D


func _ready() -> void:
	_camera = get_parent().get_node_or_null("Camera2D") as Camera2D
	var rect := _map_rect()
	_build_parallax(rect)
	_build_particles(rect)
	_build_lights(rect)


func _process(_delta: float) -> void:
	if _camera == null:
		return
	var cam := _camera.global_position
	for layer in _layers:
		# screen position = world - cam * factor  =>  offset = cam * (1 - factor)
		(layer["node"] as Node2D).position = cam * (1.0 - layer["factor"])


func _map_rect() -> Rect2:
	var tilemap := get_parent().get_node_or_null("TileMap") as TileMap
	if tilemap == null:
		return Rect2(0, 0, 6016, 3840)
	var used := tilemap.get_used_rect()
	var cs := tilemap.tile_set.tile_size
	return Rect2(used.position.x * cs.x, used.position.y * cs.y,
			(used.end.x - used.position.x + 1) * cs.x,
			(used.end.y - used.position.y + 1) * cs.y)


func _build_parallax(rect: Rect2) -> void:
	for spec in [[PARALLAX_FAR, 0.10], [PARALLAX_NEAR, 0.16]]:
		var factor: float = spec[0]
		var alpha: float = spec[1]
		var layer := Node2D.new()
		layer.name = "ParallaxFar" if factor == PARALLAX_FAR else "ParallaxNear"
		layer.set_meta("parallax_factor", factor)
		# The opaque TileMap sits at z=0; a haze layer below it is never
		# visible. Keep the layers just above the ground (below particles
		# z=5 / lights z=6) with the existing low alphas so they read as haze.
		layer.z_index = 1 if factor == PARALLAX_FAR else 2
		add_child(layer)
		_layers.append({"node": layer, "factor": factor})
		var tex := cloud_texture()
		var step_x := rect.size.x / 3.0
		var step_y := rect.size.y / 2.0
		for i in 6:
			var s := Sprite2D.new()
			s.texture = tex
			s.position = Vector2(
					rect.position.x + (i % 3) * step_x + step_x * 0.5,
					rect.position.y + (i / 3) * step_y + step_y * 0.5)
			s.scale = Vector2(3.0, 2.2)
			s.modulate = Color(1, 1, 1, alpha)
			layer.add_child(s)


func _build_particles(rect: Rect2) -> void:
	var per_emitter := int(AMBIENT_PARTICLE_BUDGET / EMITTER_COUNT)
	var tex := dot_texture()
	for i in EMITTER_COUNT:
		var p := GPUParticles2D.new()
		p.name = "AmbientParticles%d" % i
		p.amount = per_emitter
		p.lifetime = 6.0
		p.texture = tex
		p.z_index = 5
		var mat := ParticleProcessMaterial.new()
		mat.direction = Vector3(0.15, -1.0, 0)
		mat.spread = 30.0
		mat.gravity = Vector3(0, -3, 0)
		mat.initial_velocity_min = 6.0
		mat.initial_velocity_max = 16.0
		mat.scale_min = 0.25
		mat.scale_max = 0.7
		mat.color = Color(1, 1, 0.9, 0.45)
		p.process_material = mat
		p.position = Vector2(
				rect.position.x + rect.size.x * (0.2 + 0.3 * i),
				rect.position.y + rect.size.y * 0.75)
		add_child(p)


func _build_lights(rect: Rect2) -> void:
	var tex := light_texture()
	var objective := get_parent().get_node_or_null("Objective")
	var spots := [rect.position + rect.size * 0.5]
	if objective != null:
		spots.append((objective as Node2D).global_position)
	var spawner := get_parent().get_node_or_null("Spawner")
	if spawner != null:
		var spawns := spawner.get_node("SpawnsContainer").get_children()
		if not spawns.is_empty():
			spots.append((spawns[0] as Node2D).global_position)
	for i in spots.size():
		var l := PointLight2D.new()
		l.name = "AmbientLight%d" % i
		l.texture = tex
		l.energy = 0.55
		l.texture_scale = 5.0
		l.color = Color(1.0, 0.92, 0.78)
		l.z_index = 6
		l.position = spots[i]
		add_child(l)


## Soft cloud blob, 256px, generated once (deterministic seed).
static func cloud_texture() -> Texture2D:
	if _cloud_tex != null:
		return _cloud_tex
	var img := Image.create(256, 256, false, Image.FORMAT_RGBA8)
	img.fill(Color(1, 1, 1, 0))
	var rng := RandomNumberGenerator.new()
	rng.seed = 20261215
	for b in 14:
		var cx := rng.randf_range(48, 208)
		var cy := rng.randf_range(48, 208)
		var r := rng.randf_range(30, 62)
		for y in range(maxi(0, int(cy - r)), mini(256, int(cy + r) + 1)):
			for x in range(maxi(0, int(cx - r)), mini(256, int(cx + r) + 1)):
				var d := Vector2(x - cx, y - cy).length() / r
				if d < 1.0:
					var a := (1.0 - d) * 0.55
					var px := img.get_pixel(x, y)
					if a > px.a:
						img.set_pixel(x, y, Color(1, 1, 1, a))
	_cloud_tex = ImageTexture.create_from_image(img)
	return _cloud_tex


## Soft round dot, 32px, generated once.
static func dot_texture() -> Texture2D:
	if _dot_tex != null:
		return _dot_tex
	var img := Image.create(32, 32, false, Image.FORMAT_RGBA8)
	img.fill(Color(1, 1, 1, 0))
	for y in 32:
		for x in 32:
			var d := Vector2(x - 16, y - 16).length() / 16.0
			if d < 1.0:
				img.set_pixel(x, y, Color(1, 1, 1, (1.0 - d) * (1.0 - d)))
	_dot_tex = ImageTexture.create_from_image(img)
	return _dot_tex


## Radial falloff light sprite, 128px, generated once.
static func light_texture() -> Texture2D:
	if _light_tex != null:
		return _light_tex
	var img := Image.create(128, 128, false, Image.FORMAT_RGBA8)
	img.fill(Color(1, 1, 1, 0))
	for y in 128:
		for x in 128:
			var d := Vector2(x - 64, y - 64).length() / 64.0
			if d < 1.0:
				var a := (1.0 - d) * (1.0 - d)
				img.set_pixel(x, y, Color(1, 1, 1, a))
	_light_tex = ImageTexture.create_from_image(img)
	return _light_tex