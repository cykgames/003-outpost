extends Projectile


@export var steer_force: int = 40

var acceleration: Vector2


## Reset steering state on (re)launch: a pooled missile must start from zero
## acceleration exactly like a freshly instantiated one, otherwise reuse
## carries the previous flight's accumulated steering residue.
func start(_position: Vector2, _rotation: float, _speed: int, _damage: int, _target=null) -> void:
	acceleration = Vector2.ZERO
	super(_position, _rotation, _speed, _damage, _target)


func _physics_process(delta: float) -> void:
	if is_instance_valid(target):
		acceleration += _steer()
		velocity += acceleration * delta
		velocity = velocity.limit_length(speed)
		rotation = velocity.angle()
	global_position += velocity * delta


func _steer() -> Vector2:
	# calculate the desired direction vector at maximum speed
	var desired := global_position.direction_to(target.global_position) * speed
	# return the amount we can turn towards the desired direction
	return velocity.direction_to(desired) * steer_force
