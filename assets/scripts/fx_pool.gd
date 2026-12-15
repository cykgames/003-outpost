extends Node
# Pools projectile instances so shooting never instantiates/frees per shot.
# Autoload "FxPool". Released projectiles stay under `root` (hidden, physics
# off) until acquired again; the whole pool is dropped on every scene change
# so a map switch never leaks in-flight or idle projectiles.

const MAX_PER_TYPE := 64

var root := Node2D.new()
var _free := {}
var _active := {}


func _ready() -> void:
	root.name = "FxPoolRoot"
	add_child(root)
	get_tree().scene_changed.connect(_on_scene_changed)


## Returns a ready-to-start projectile for `path`, reusing a released one
## when available. The caller must call Projectile.start() on the result.
func acquire(path: String) -> Node:
	var arr: Array = _free.get(path, [])
	var p: Node
	if arr.is_empty():
		p = load(path).instantiate()
		p.set_meta("fxpool_path", path)
		root.add_child(p)
	else:
		p = arr.pop_back()
	var active: Array = _active.get(path, [])
	active.append(p)
	_active[path] = active
	p.prepare()
	return p


## Returns a projectile to the pool. Idempotent; over-cap entries are freed.
func release(p: Node) -> void:
	if p == null or not is_instance_valid(p):
		return
	if p.pool_flag():
		return
	var path: String = p.get_meta("fxpool_path", "")
	var active: Array = _active.get(path, [])
	if p in active:
		active.erase(p)
		_active[path] = active
	p.set_pool_flag(true)
	var parent := p.get_parent()
	if parent != null:
		parent.remove_child(p)
	root.add_child(p)
	p.set_physics_process(false)
	p.hide()
	p.get_node("HitVfx").hide()
	# Direct disable (not deferred) so the collision-off state is observable
	# immediately after release() returns, matching prepare()'s direct enable.
	var collision_shape := p.get_node_or_null("CollisionShape2D") as CollisionShape2D
	if collision_shape != null:
		collision_shape.disabled = true
	var lifetime := p.get_node_or_null("LifetimeTimer") as Timer
	if lifetime != null:
		lifetime.stop()
	var arr: Array = _free.get(path, [])
	arr.append(p)
	_free[path] = arr
	if arr.size() > MAX_PER_TYPE:
		var old: Node = arr.pop_front()
		old.queue_free()


func _on_scene_changed() -> void:
	for path in _active.keys():
		for p in _active[path]:
			if is_instance_valid(p):
				p.queue_free()
	for path in _free.keys():
		for p in _free[path]:
			if is_instance_valid(p):
				p.queue_free()
	_active.clear()
	_free.clear()