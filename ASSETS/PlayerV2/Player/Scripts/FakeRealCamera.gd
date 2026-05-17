extends Camera3D

@onready var cam = get_parent()
@onready var head = get_parent()
@onready var player = get_parent().get_parent().get_parent().get_parent()
@export var noise : NoiseTexture2D
@export var rc = Vector3()
@export var mainscale = 0.5;
var time = 0;
var bntime = 0;
var y = 0

var runvec = Vector3(0,0,0)
var tiltvec = Vector3.ZERO

var sprspdx = 0
var sprspdy = 0

#noise
var sineaddend = 0


var firevec = Vector3.ZERO
var fvec = Vector3.ZERO



func _ready():
	top_level=false
	current = true



func _physics_process(delta):
	
	#y=lerpf(y,cam.global_transform.origin.y,0.9)
	
	#global_transform.origin = Vector3(cam.global_transform.origin.x,y,cam.global_transform.origin.z)
	global_transform.origin = cam.global_transform.origin
	
	#rotation = 
	camtilt()
	


func camtilt():
	var def_bob_value = 1.0
	var bob_scale = def_bob_value
	var tilt_scale = 0.003375*bob_scale
	var input_velocity = player.linear_velocity
	var camera_basis = global_transform.basis.inverse()
	var local_velocity = camera_basis*(input_velocity)
	var strafe_direction = local_velocity.x
	var clamprange = 0.1
	var final_vec = clamp(strafe_direction * tilt_scale,-clamprange,clamprange)
	#print(final_vec)
	var tvc = Vector3(0, 0, final_vec) # Tilt along the X axis
	tiltvec = tiltvec.lerp(tvc, 0.125)
	rotation = tiltvec
	














##
