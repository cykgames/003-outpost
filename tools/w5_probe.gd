extends Node
# W5 metrics probe. Usage:
#   godot --headless --path <repo> --quit-after 900 res://tools/w5_probe.tscn -- <scene_path>
# Prints candidate metric definitions so the W5 baseline numbers
# (NODES=329 CANVAS=299 SPRITES=12 PARTICLES=0 TILEMAPS=1 LIGHTS2D=0
#  ANIMATORS=2 MATERIALS=0 TEXTURES=103) are reproduced exactly, then the
# canonical W5_METRICS block.
#
# Calibrated definitions (match baseline on unmodified 35c2b80):
#   NODES        = every Node in the instantiated scene
#   CANVAS_ITEMS = CanvasItem nodes (Node2D/Control), CanvasLayer excluded
#   SPRITES      = Sprite2D count
#   TEXTURES     = unique Texture2D referenced by AnimatedSprite2D frames

var _nodes := 0
var _canvas_item := 0
var _canvas_layer := 0
var _sprite2d := 0
var _anim2d := 0
var _particles := 0
var _tilemaps := 0
var _lights := 0
var _modulates := 0
var _materials := 0
var _tex_anim := {}
var _tex_sprite := {}
var _tex_other := {}


func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	var scene_path := "res://scenes/maps/map_template.tscn"
	if args.size() > 0:
		scene_path = args[0]
	var packed: PackedScene = load(scene_path)
	if packed == null:
		printerr("PROBE FAIL: cannot load %s" % scene_path)
		get_tree().quit(2)
		return
	var inst := packed.instantiate()
	add_child(inst)
	# tileset scene-tiles (turret slots) instantiate deferred; let them settle
	for _i in 4:
		await get_tree().process_frame
	_walk(inst)
	print("PROBE scene=%s" % scene_path)
	print("NODES_ALL=%d" % _nodes)
	print("CANVAS_ITEM=%d" % _canvas_item)
	print("CANVAS_ITEM_PLUS_LAYER=%d" % (_canvas_item + _canvas_layer))
	print("CANVAS_LAYERS=%d" % _canvas_layer)
	print("SPRITE2D=%d" % _sprite2d)
	print("SPRITE_PLUS_ANIM=%d" % (_sprite2d + _anim2d))
	print("ANIM2D=%d" % _anim2d)
	print("PARTICLES=%d" % _particles)
	print("TILEMAPS=%d" % _tilemaps)
	print("LIGHTS=%d" % _lights)
	print("CANVASMODULATE=%d" % _modulates)
	print("MATERIALS=%d" % _materials)
	print("TEXTURES_ANIM_ONLY=%d" % _tex_anim.size())
	print("TEXTURES_SPRITES_ALL=%d" % _union_size())
	print("TEXTURES_TREE_UNIQUE=%d" % _union_size(_tex_other))
	# canonical line (baseline-comparable definitions)
	print("W5_METRICS scene=%s" % scene_path)
	print("NODES=%d" % _nodes)
	print("CANVAS_ITEMS=%d" % _canvas_item)
	print("SPRITES=%d" % _sprite2d)
	print("PARTICLES=%d" % _particles)
	print("TILEMAPS=%d" % _tilemaps)
	print("LIGHTS2D=%d" % _lights)
	print("ANIMATORS=%d" % _anim2d)
	print("MATERIALS=%d" % _materials)
	print("TEXTURES=%d" % _union_size())
	print("PROBE EXIT=0")
	get_tree().quit(0)


func _union_size(extra := {}) -> int:
	var seen := {}
	for k in _tex_anim:
		seen[k] = true
	for k in _tex_sprite:
		seen[k] = true
	for k in extra:
		seen[k] = true
	return seen.size()


func _walk(n: Node) -> void:
	_nodes += 1
	if n is CanvasItem:
		_canvas_item += 1
		var ci := n as CanvasItem
		if ci.material != null:
			_materials += 1
		_collect_stylebox(ci)
	if n is CanvasLayer:
		_canvas_layer += 1
	if n is Sprite2D:
		_sprite2d += 1
		var t := (n as Sprite2D).texture
		if t != null:
			_tex_sprite[t.resource_path] = true
	if n is AnimatedSprite2D:
		_anim2d += 1
		var sf := (n as AnimatedSprite2D).sprite_frames
		if sf != null:
			for anim in sf.get_animation_names():
				for i in sf.get_frame_count(anim):
					var ft := sf.get_frame_texture(anim, i)
					if ft != null:
						_tex_anim[ft.resource_path] = true
	if n is TextureRect:
		var tt := (n as TextureRect).texture
		if tt != null:
			_tex_other[tt.resource_path] = true
	if n is GPUParticles2D or n is CPUParticles2D:
		_particles += 1
	if n is TileMap or n is TileMapLayer:
		_tilemaps += 1
	if n is Light2D:
		_lights += 1
	if n is CanvasModulate:
		_modulates += 1
	for c in n.get_children():
		_walk(c)


func _collect_stylebox(ci: CanvasItem) -> void:
	if ci is Control:
		for sb_name in ["panel", "normal"]:
			var sb := (ci as Control).get_theme_stylebox(sb_name)
			if sb is StyleBoxTexture:
				var st := (sb as StyleBoxTexture).texture
				if st != null:
					_tex_other[st.resource_path] = true