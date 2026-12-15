class_name Projectile
extends Area2D
# This class extends the Area2D node because we don't need advanced
# physics or player-controlled movement.
# It also uses a VisibleOnScreenNotifier2D node to hide/show this scene 
# when the projectile exits/enters the screen improve performance.
# A lifetime parameter ensures that projectiles will be freed if they don't
# hit anything.
# Its parameters, such as collision_mask, speed and damage are set
# by parent Shooter scenes.


@export var lifetime: int = 10  # seconds

var speed: int
var damage: int
var velocity: Vector2
var target  # homing missiles only
# Pool membership flag: true while the instance sits in FxPool's free list.
# Underscore-prefixed script vars are exposed through Object.get/set under
# their backing-property name, without the leading underscore.
var _fxpool_in_pool := false
# Re-arm guard: _explode() disables collision via deferred writes (required
# inside signal callbacks); prepare() re-enables it directly, so a projectile
# re-acquired in the same frame must not have its pending disable flush land
# on the fresh state.
var _exploded := false


func pool_flag() -> bool:
	return _fxpool_in_pool


func set_pool_flag(value: bool) -> void:
	_fxpool_in_pool = value

@onready var sprite := $Sprite2D as Sprite2D
@onready var hit_vfx := $HitVfx as AnimatedSprite2D
@onready var collision_shape := $CollisionShape2D as CollisionShape2D
@onready var visibility_notifier := $VisibleOnScreenNotifier2D as VisibleOnScreenNotifier2D
@onready var lifetime_timer := $LifetimeTimer as Timer


func _ready() -> void:
	hit_vfx.hide()
	# handle visibility via VisibleOnScreenNotifier2D node
	visibility_notifier.screen_entered.connect(_on_screen_entered)
	visibility_notifier.screen_exited.connect(hide)
	# create a one-shot timer for lifetime
	lifetime_timer.one_shot = true
	lifetime_timer.start(lifetime)


## Called by FxPool when this instance is (re)used: restores the state a
## freshly instantiated projectile would have.
func prepare() -> void:
	set_pool_flag(false)
	sprite.show()
	hit_vfx.hide()
	# Direct (not deferred) so a re-acquired projectile is collision-ready in
	# the same frame the shooter starts it. _explode() disables collision via
	# deferred writes (engine requirement inside signal callbacks); clear the
	# re-arm guard so a pending disable flush cannot clobber this fresh state.
	_exploded = false
	collision_shape.disabled = false
	monitoring = true
	monitorable = true
	set_physics_process(true)
	lifetime_timer.start(lifetime)
	visible = true


func _on_screen_entered() -> void:
	# pooled (released) projectiles must stay hidden until acquired again
	if not pool_flag():
		show()


func _physics_process(delta: float) -> void:
	global_position += velocity * delta


# Called by the turret, which instantiates a projectile and (optionally)
# gives it a target
func start(_position: Vector2, _rotation: float, _speed: int, _damage: int, _target=null) -> void:
	global_position = _position
	rotation = _rotation
	speed = _speed
	damage = _damage
	target = _target
	velocity = Vector2.RIGHT.rotated(_rotation) * speed


# Each child of this scene will have a different collision mask.
# Thus we can be sure the right method will be triggered by each instance
func _on_projectile_body_entered(body: Node2D) -> void:
	if body is Enemy:
		(body.state_machine as EnemyFSM).is_hit(damage)
		_explode()
	elif body is Turret:
		(body as Turret).health -= damage
		_explode()


# See comment on the method above
func _on_projectile_area_entered(area: Area2D) -> void:
	if area is Objective:
		(area as Objective).health -= damage
		_explode()


func _explode() -> void:
	# Stop the bullet and disable collision. The one-shot timer is started
	# only when the projectile is still active, so duplicate hit callbacks
	# cannot schedule a second release.
	if pool_flag():
		return
	if _exploded:
		return
	_exploded = true
	set_physics_process(false)
	set_process(false)
	# Deferred writes are REQUIRED here: _explode() runs inside the
	# body_entered/area_entered signal callbacks, and the engine rejects
	# direct collision-state changes during signal dispatch / query flush
	# ("Function blocked during in/out signal", "Can't change this state
	# while flushing queries"). prepare() re-arms directly and clears the
	# _exploded guard, so a same-frame re-acquire is not clobbered by the
	# pending flush.
	set_deferred("monitoring", false)
	set_deferred("monitorable", false)
	collision_shape.set_deferred("disabled", true)
	# play vfx
	sprite.hide()
	hit_vfx.show()
	hit_vfx.play("hit")
	lifetime_timer.start(lifetime)


func _on_lifetime_timer_timeout() -> void:
	_retire()


func _on_hit_vfx_animation_finished() -> void:
	_retire()


## Return to the FxPool instead of freeing; falls back to queue_free when the
## autoload is absent (e.g. bare tool scenes).
func _retire() -> void:
	var pool := get_node_or_null("/root/FxPool")
	if pool != null:
		pool.release(self)
	else:
		queue_free()
