extends Camera3D
@onready var ray = get_node("Dofray")
@onready var frcam = get_node("FakeRealCamera")

var raylength = 0
var focspeed = 1.0

var frot = Vector3(0,0,0)
var addend = 0
#zoom
const zoomspeed = 0.2
var ofov = 60.0
var zfov = 30.0
var cfov = ofov

#noise
var sineaddend = 0
var selfrot = 0

#sine stuff
var time = 0
var time2 = 0

func _ready():
	raylength = 0
	#Globals.camera = self
	
	#noise.period = 20.0
	#noise.persistence = 0.8




func _physics_process(delta):
	
	
	#get_parent().get_parent().add_constant_torque(Vector3(0,addend,0))
	
	
	
	zoom()

func player_camera_settings():
	
	ofov = 75.0
	zfov = 30.0
	cfov = ofov
	
	#frcam.attributes.dof_blur_far_enabled = Settings.dof
	#frcam.attributes.dof_blur_near_enabled = Settings.dof
	

func _process(delta):
	player_camera_settings()
	raylength += ((abs(ray.get_collision_point()-global_transform.origin).length())-raylength)*0.5
	
	#frcam.attributes.dof_blur_far_distance = raylength
	#frcam.attributes.dof_blur_near_distance = raylength
	#
	#frcam.attributes.dof_blur_near_transition = raylength
	#frcam.attributes.dof_blur_far_transition = raylength
	#
	##attributes.dof_blur_amount = abs(-raylength+ray.target_position.z)/ray.target_position.z
	#
	#var dofmp = 0.25
	#focspeed = 8.0
	#if raylength<3:
		#frcam.attributes.dof_blur_amount += ((dofmp*0.25)-attributes.dof_blur_amount)*(0.025*focspeed)
	#else:
		#frcam.attributes.dof_blur_amount += (0.0-attributes.dof_blur_amount)*(0.025*focspeed)
#
	#
	#if raylength<1:
		#frcam.attributes.dof_blur_amount += ((dofmp*0.5)-attributes.dof_blur_amount)*(0.025*focspeed)
	#else:
		#frcam.attributes.dof_blur_amount += (0.0-attributes.dof_blur_amount)*(0.025*focspeed)
	#
	#
	#frcam.attributes.dof_blur_amount = clamp(frcam.attributes.dof_blur_amount,0.0,Settings.dof_strength)

func get_active_viewmodel():
	return 
	


var focus = false
func zoom():
	var ownr = get_parent().get_parent().get_parent()
	var owvel = ownr.linear_velocity*Vector3(1.0,0.0,1.0)
	var sprinting = ownr.sprinting and owvel.length()>0.5 and !ownr.crouching
	
	var pcompscale = 1.05
	
	var pvec = 1.0
	
	if focus:
		frcam.fov = lerpf(frcam.fov,zfov*pvec,zoomspeed)
		#frcam.attributes.dof_blur_amount = clamp(frcam.fov-zfov,0,0.33)
	else:
		#frcam.fov = lerpf(frcam.fov,ofov,zoomspeed*0.25)
		if !sprinting:
			frcam.fov = lerpf(frcam.fov,ofov*pvec,zoomspeed*0.25)
		else:
			frcam.fov = lerpf(frcam.fov,ofov*0.85*pvec,zoomspeed*0.25)
	
	#if focus:
		#frcam.fov = lerpf(frcam.fov,zfov,zoomspeed)
		##frcam.attributes.dof_blur_amount = clamp(frcam.fov-zfov,0,0.33)
	#else:
		#if !sprinting:
			#frcam.fov = lerpf(frcam.fov,ofov,zoomspeed/1.5)
		#else:
			#frcam.fov = lerpf(frcam.fov,ofov*0.85,zoomspeed*0.25)
		#
	
	




















###
