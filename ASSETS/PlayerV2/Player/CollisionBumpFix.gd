#ripped from the vehicle suspension module but works great in this case xd
extends Node3D
@export var enabled = true;
#SUSPENSION ATTRIBUTES
const bump = 1.5 #2.0
const rebound = 1.0 #1.0
const stiffness = ((bump/rebound)/2)*1.0

const rest_margin: float = 0.0  # vertical offset from mount point to "resting" ray start (usually negative/down)
const max_length: float = 0.25

var _body: RigidBody3D = null
var suspension_ray: RayCast3D = null
var prev_compress: float = 0.0
var compress: float = 0.0

func _ready():
	_body = get_parent() as RigidBody3D
	if not _body:
		push_error("SuspensionModule must be child of a RigidBody3D!")
		queue_free()
		return

	# Find or create the raycast child
	suspension_ray = $suspension_ray as RayCast3D
	if not suspension_ray:
		
		
		suspension_ray = RayCast3D.new()
		suspension_ray.name = "suspension_ray"
		suspension_ray.enabled = true
		suspension_ray.add_exception(_body)
		
		suspension_ray.set_collision_mask_value(1, true)
		suspension_ray.set_collision_mask_value(2, true)
		suspension_ray.set_collision_mask_value(3, true)
		suspension_ray.set_collision_mask_value(4, true)
		suspension_ray.set_collision_mask_value(6, true)
		suspension_ray.set_collision_mask_value(18, true)
		suspension_ray.set_collision_mask_value(19, true)
		suspension_ray.set_collision_mask_value(20, true)
		
		add_child(suspension_ray)
		suspension_ray.target_position = Vector3(0.0,-max_length,0.0)
		suspension_ray.position.y = rest_margin

func get_car():
	return _body

func get_hit_length():
	var iscol = suspension_ray.is_colliding()
	var length = suspension_ray.target_position.length()
	if iscol:
		var collision_point = suspension_ray.get_collision_point()
		length = global_position.distance_to(collision_point)
	
	return length


func get_compression(delta):
	var y_force = 0.0
	var spring = ((get_car().mass/9.8)*stiffness)
	var max_length = suspension_ray.target_position.length()
	var current_length = get_hit_length()
	prev_compress = compress
	compress = 1 - (current_length / max_length)  # 1 is fully compressed
	y_force = spring * compress * max_length
	if (compress - prev_compress) >= 0:
		y_force += bump * (compress - prev_compress) / delta
	else:
		y_force += rebound * (compress - prev_compress) / delta

	return y_force


func _physics_process(delta):
	if enabled:
		var pos = global_transform.origin
		var y_force = get_compression(delta)
		
		var contact = suspension_ray.get_collision_point() - get_car().global_transform.origin
		var normal = suspension_ray.get_collision_normal()
		
		get_car().apply_impulse(normal * y_force * Engine.time_scale, contact)
	














###
