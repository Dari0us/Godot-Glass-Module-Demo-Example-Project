extends RigidBody3D


#ONREADIES
@onready var upperbody = $"UpperBody"
@onready var lowerbody = $"LowerBody"
@onready var footray = $"LowerBody/FootRay"
@onready var stepray = $"LowerBody/StepRay"
@onready var crouchray = $"UpperBody/CrouchRay"
@onready var footing = $"Footing"
@onready var airmove = $"AirMove"
@onready var headheight = $"HeadDelta/HeadHeight"
@onready var headdelta = $"HeadDelta"
@onready var cam = $"HeadDelta/HeadHeight/Camera"
@onready var frcam = $"HeadDelta/HeadHeight/Camera/FakeRealCamera"

#PROPERTIES AND SETTINGS

var health = 100

var faction_id = 1

var hit = 2
var ohit = hit

var default_gravity = PI/2.0

var SPEED = 3.0

var sprint_speed = 2.5
var osprint_speed = sprint_speed
var walking_slowness = 2.0 #HIGHER IS SLOWER
var crouch_slowness = 2.5

var dev_speed = 50.0

var accel = 0.1
var stoppage = 0.12

var oaccel = accel
var ostoppage = stoppage

var jump_force = 7.5
var jumptimer = 0.375
var ojumptimer = jumptimer

var crouching = false
var altcrouch = false
var crouch = false
var walk_toggle = false #JOGGING OR RUNNING


var ospeed = SPEED
var moving = 0 #0 not moving; 1 moving with input; 2 sliding without input

#MOUSE

#PHYSICAL SHAPE
@export var height = 2.0

@export var stepsize = 0.5
@export var stepheading = 1.25 #multiplier

@export var width = 0.25

#SPECIFICS
@export var max_stepping_angle = 12.25
@export var max_jumping_angle = 45.0

var is_seated = false

#MISC
var fwd = 0.0
var rgt = 0.0
var forward = Vector3.ZERO
var right = Vector3.ZERO
var turnspeed = PI*PI

var defoffset = 1.0
var relative = Vector2.ZERO
var direction = Vector3.ZERO

@onready var area = null
@onready var areacol = null
var area_is_colliding
var mvel = Vector3.ZERO
var altconditionmultiplier = 0.0
var slope_angle = 0.0
var steptimer = 0.125
var osteptimer = steptimer
var canstep = false
var hh = Vector3.ZERO
var steppos = Vector3.ZERO
var lowerbodytransform = 0.0
var physicsupdated = false
var input_dir = Input.get_vector("left", "right", "up", "down")
var lpos = Vector3.ZERO
var headheight_deftrans
var currentheight
var postjumptimer = 0.25
var opostjumptimer = postjumptimer
var tspd = 0.0
var footedframes = 3 #ACCUMULATE OVER HOW MANY FRAMES
var ofootedframes = footedframes
var footed = false

var unfucktimer = 0.25
var ounfucktimer = unfucktimer

var landingtimer = 0.1
var olandingtimer = landingtimer

var ujitter_timer = 0.5
var oujitter_timer = ujitter_timer
var com = false

var sprinting = false
#falling
var falling = false
var falltimer = 0.75
var ofalltimer = falltimer

var grounded = false

var frequency = 0.0
var tfrequency = 0.0

var addend = 0

var sinemod = 16.0
var osinemod = sinemod

var spawntrans = transform
var prerestarttimer = 1.0
var oprerestarttimer = prerestarttimer

var footsteptime = 0.0
var prev_r = 0.0
var vecvol = 0.0
var footstepvolume = 6.5

var speed_limit = false #true - walk only; false - uncapped (jog/sprint unlimited)
var mouse_blocked = false
var attack_blocked = false
var equip_blocked = false
var movement_blocked = false

var stamina_lower_limit = 0.5;
var stamina_locked = false
var stamina_lock_timer = 5.0
var ostamina_lock_timer = 5.0


signal footstep



func set_physics_state(enable):
	for i in get_children():
		if i is CollisionShape3D:
			i.disabled = !enable
	
	freeze_mode = RigidBody3D.FREEZE_MODE_STATIC
	freeze = !enable
	
	
	#axis_lock_angular_x = !enable
	#axis_lock_angular_y = !enable
	#axis_lock_angular_z = !enable


func _ready():
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	headheight_deftrans = headheight.transform
	prep_groups()
	update_player_shape(height,width,stepsize,stepheading)
	process_stepping()
	#grant_puppet()
	#ground_player()



func prep_groups():
	add_to_group("mobs")
	add_to_group("players")

#func ground_player():
	#var plpos = global_transform.origin
	#var posraw = Vector2(plpos.x,plpos.z)
	#global_transform.origin.y = Terrain.get_height(posraw)+5.0
	#

func prep_area():
	area = Area3D.new()
	areacol = CollisionShape3D.new()
	area.add_child(areacol)
	
	area.set_collision_layer_value(1,0)
	area.set_collision_mask_value(1,1)
	area.set_collision_mask_value(2,1)
	
	add_child(area)
	#PLUG THE SIGNALS
	area.connect("body_entered", Callable(self, "_on_body_entered"))
	area.connect("body_exited", Callable(self, "_on_body_exited"))
	
	
	
	


func reset_headtransform(dir):
	headdelta.transform = Transform3D.IDENTITY
	rotation = Vector3.ZERO
	headheight.transform.origin = headheight_deftrans.origin
	headheight.rotation.x = 0.0
	headheight.rotation.z = 0.0
	headheight.rotation.y = dir
	





#func ai_affect():
	#if !Globals.devmode:
		#Signals.emit_signal("alert_position",global_position)
	#
	#
	#pass

func _process(delta):
	mouse_input()
	
	
	#ai_affect()
	

var linmp = 1.0
var inherited_velocity = Vector3.ZERO
func proc_seating_fixes():
	if is_seated:
		linmp = 0.0
		linear_velocity = Vector3.ZERO
	else:
		
		if linmp<1.0:
			if inherited_velocity.length()<6.0:
				linmp += 0.05
			else:
				linmp += 0.005
		
		linmp = clamp(linmp,0.0,1.0)
	
	if linmp<1.0: ##THIS PART OF THE CODE LETS ME JUMP REALLY HIGH AS IF THERE IS LESS GRAVITY
		
		linear_velocity.x = inherited_velocity.x*lerp(1.0,0.0,linmp)
		linear_velocity.z = inherited_velocity.z*lerp(1.0,0.0,linmp)
		pass
	
	
	



func _physics_process(delta):
	#lerp_camera()
	proc_seating_fixes()
	axis_lock_linear_y = false
	linear_damp = 0.0
	
	modulate_speeds()
	
	slope_conditions()
	
	process_movement()
	
	process_crouching()
	
	process_stepping()
	
	apply_slope_stabilize()
	
	grounding()
	
	
	unstuck_jitter()
	
	proc_footstep_sfx()

var should_emit_footstep = false
func proc_footstep_sfx():
	footsteptime += frequency
	
	#CONTROL
	var ampx = 0.225
	
	#BREATHING
	var bfreq = 0.5

	#RUNNING SINES
	
	var rxfreq = 64
	var ryfreq = 64
	var rzfreq = 96
	
	var rxamplitude = (0.5*ampx)*1.0
	var ryamplitude = (0.75*ampx)*1.0
	var rzamplitude = (0.25*ampx)*1.0
	
	var rx = deg_to_rad(sin(footsteptime * rxfreq) * rxamplitude)
	var ry = deg_to_rad(cos((footsteptime-3.33) * ryfreq) * ryamplitude)
	var rz = deg_to_rad(cos((footsteptime) * rzfreq) * rzamplitude)
	
	if grounded:
		var offset = 0.00015
		#print(prev_r)
		if prev_r < 0.0-offset and ry >= 0.0-offset:
			#footstepaudio.play()
			should_emit_footstep = true
			
		prev_r = ry
		var tempvol = clamp(mvel.length(),0.0,footstepvolume)
		vecvol = lerp(vecvol,tempvol,0.01)
		if should_emit_footstep:
			#footstepaudio.volume_db = linear_to_db(vecvol)
			emit_signal("footstep",vecvol)
			should_emit_footstep = false
	
	



func unstuck_jitter():
	if ujitter_timer >0.0:
		ujitter_timer-=get_physics_process_delta_time()
	else:
		com = !com
		if com:
			center_of_mass_mode = RigidBody3D.CENTER_OF_MASS_MODE_AUTO
		else:
			center_of_mass_mode = RigidBody3D.CENTER_OF_MASS_MODE_CUSTOM
		ujitter_timer = oujitter_timer

func sprint_bobbing():
	
	if !is_seated:
		mvel = linear_velocity*Vector3(1.0,0.0,1.0)
	else:
		mvel = Vector3.ZERO
		
	# Assuming mvel is a Vector3 representing the player's velocity
	var mvel_length = mvel.length()
	
	# Define the threshold speed for resetting the bob frequency
	var reset_threshold = (ospeed*sprint_speed) #8.75
	
	var perc = 0.8
	
	#FIXING MOVEMENT SINE PER MSTATE
	var movementstate
	if !sprinting:
		movementstate = int(!walk_toggle)
	else:
		movementstate = 2
	
	
	
	if movementstate == 0:
		sinemod = 4.0
	if movementstate == 1:
		sinemod = 6.0
	if movementstate == 2:
		sinemod = 9.0
	
	osinemod = lerp(osinemod,sinemod,0.03375)
	
	var sinefreq = floor(ospeed*(osprint_speed))*osinemod
	var phasemp = 0.5
	var freq_scale = 6.25
	
	# Check if the speed exceeds the threshold
	if mvel_length>reset_threshold*perc:
		tfrequency = (mvel_length*phasemp) / sinefreq * freq_scale
	else:
		tfrequency = mvel_length / (sinefreq*1.5) * freq_scale
	
	frequency = lerp(frequency,tfrequency,0.1)
	
	



func grounding():
	grounded = _is_on_floor()
	if !grounded:
		if falltimer>0.0:
			falltimer-=get_physics_process_delta_time()
		else:
			falling = true
			falltimer = ofalltimer
	else:
		falling = false
		falltimer = ofalltimer

func lerp_camera():
	
	#headheight.top_level = true
	
	var ht = currentheight
	
	#headheight.global_transform.origin.x = global_transform.origin.x
	#headheight.global_transform.origin.z = global_transform.origin.z
	
	var from = headheight.global_transform.origin.y
	var to = global_transform.origin.y+ht
	
	
	headheight.global_transform.origin.y = lerp(from,to,0.675)
	

func process_stepping_secondary():
	#RESERVED FOR FUTURE STEPRAY
	var devcube = stepray.get_child(0)
	
	
	var stepheading = 1.5 #multiplier for the forward vector
	
	var movement = get_movement()
	
	stepray.global_transform.origin.y = global_transform.origin.y+currentheight+0.0875
	stepray.global_transform.origin.x = global_transform.origin.x+movement.x*width*stepheading
	stepray.global_transform.origin.z = global_transform.origin.z+movement.z*width*stepheading
	stepray.target_position.y = -currentheight*0.99
	
	var sraypos = stepray.get_collision_point()
	var sraynormal = stepray.get_collision_normal()
	
	var smax = max_stepping_angle  # in degrees.
	
	#slope_angle = lerp_angle(slope_angle,(acos(raynormal.dot(Vector3(0.0, 1.0, 0.0)))),0.0625)
	var slope = (acos(sraynormal.dot(Vector3(0.0, 1.0, 0.0))))
	
	var slope_angle_converted = rad_to_deg(slope)
	
	
	if devcube!=null:
		
		if slope_angle_converted<smax and stepray.is_colliding() and direction:
			devcube.global_transform.origin = sraypos
			do_step(global_transform.origin,sraypos,0.125)
			
		



func do_step(from, to, lerpspeed):
	var dist = from.distance_to(to)
	var dist_threshold = stepheading
	var slpang = rad_to_deg(slope_angle)
	#var lsp = (lerpspeed*SPEED)/ospeed/ospeed #CHANGE TO LERPSPEED IF DOESNT WORK
	var lsp = lerpspeed
	
	if to.y>from.y and grounded and postjumptimer<=0.0:
		linear_velocity*=Vector3(lsp*0.75,0.375,lsp*0.75)
		global_transform.origin.x += (to.x-global_transform.origin.x)*lsp/2
		global_transform.origin.y += ((to.y+1.5)-global_transform.origin.y)*lsp/2
		global_transform.origin.z += (to.z-global_transform.origin.z)*lsp/2
		global_transform.origin.y+=0.0125/2
		linear_velocity+=(to-global_transform.origin)*clamp(SPEED,5.0,100.0)
	





var stepping_active = false
var climbing_stairs = false
var step_spring_velocity = 0.0
var step_cooldown = 0.0
var frames_since_last_step = 0

func process_stepping():
	process_stepping_secondary()
	var movecond = input_dir.length()!=0
	#print(movecond)
	if not grounded or movement_blocked or !movecond:
		stepping_active = false
		climbing_stairs = false
		frames_since_last_step = 0
		return
	
	# Get ground height
	footray.force_raycast_update()
	if not footray.is_colliding():
		return
	var ground_y = footray.get_collision_point().y
	
	# Movement direction
	var move_dir = direction
	if move_dir.length() < 0.1:
		var vel_dir = Vector3(linear_velocity.x, 0, linear_velocity.z)
		if vel_dir.length() > 0.5:
			move_dir = vel_dir.normalized()
		else:
			return
	
	var STEP_LOOKAHEAD = width * 2.5
	var STEP_MAX_HEIGHT = stepsize * 4.0
	
	var best_step_y = -INF
	var best_confidence = 0.0
	var step_detected = false
	
	for offset_y in [0.0, 0.2, 0.4, 0.6]:
		var ray_origin = global_position + move_dir * 0.3 + Vector3(0, offset_y + 0.2, 0)
		var ray_end = ray_origin + move_dir * STEP_LOOKAHEAD + Vector3(0, -0.5, 0)
		
		var query = PhysicsRayQueryParameters3D.create(ray_origin, ray_end)
		query.collision_mask = collision_mask
		var result = get_world_3d().direct_space_state.intersect_ray(query)
		if not result:
			continue
		
		var hit_point = result.position
		var hit_normal = result.normal
		
		var vertical_score = 1.0 - abs(hit_normal.dot(Vector3.UP))
		if vertical_score < 0.1:
			continue
		
		var facing_score = max(0.0, -move_dir.dot(hit_normal))
		if facing_score < 0.2:
			continue
		
		var down_origin = hit_point + Vector3(0, STEP_MAX_HEIGHT + 0.2, 0)
		var down_end = down_origin - Vector3(0, STEP_MAX_HEIGHT + 0.5, 0)
		var down_query = PhysicsRayQueryParameters3D.create(down_origin, down_end)
		down_query.collision_mask = collision_mask
		var down_result = get_world_3d().direct_space_state.intersect_ray(down_query)
		if not down_result:
			continue
		
		var step_top_y = down_result.position.y
		var step_slope = rad_to_deg(acos(down_result.normal.dot(Vector3.UP)))
		if step_slope > 77.0:
			continue
		
		var height_diff = step_top_y - ground_y
		if height_diff < 0.01 or height_diff > STEP_MAX_HEIGHT:
			continue
		
		var confidence = vertical_score * facing_score * (height_diff / STEP_MAX_HEIGHT)
		if confidence > best_confidence:
			best_confidence = confidence
			best_step_y = height_diff
			step_detected = true
	
	# Update stair climbing state
	if step_detected and best_confidence > 0.1:
		frames_since_last_step = 0
		if not climbing_stairs:
			climbing_stairs = true
	else:
		frames_since_last_step += 1
		if frames_since_last_step > 5:  # after 5 frames without a step, assume no longer climbing
			climbing_stairs = false
	
	# Normal step boost
	if step_detected and best_confidence > 0.1:
		var error = best_step_y - (global_position.y - ground_y)
		if error > 0.01:
			var lift = clamp(error * 10.0 * best_confidence, 1.5, 8.0) * 0.25
			var forward_nudge = move_dir * clamp(error * 2.0 * best_confidence, 0.5, 3.0) * (mass / 30.0) * 0.25
			if linear_velocity.y < lift:
				linear_velocity.y = lift
			linear_velocity.x += forward_nudge.x
			linear_velocity.z += forward_nudge.z
			step_cooldown = 0.0
			
			return  # applied boost, done for this frame
	
	# Finishing push: if we were climbing stairs and now no step is detected, but we're still moving forward and there's a wall ahead
	if climbing_stairs and not step_detected and move_dir.length() > 0.5:
		# Check if there's a wall directly ahead (the final edge)
		var wall_check_origin = global_position + move_dir * 0.5 + Vector3(0, 0.5, 0)
		var wall_check_end = wall_check_origin + move_dir * 0.5
		var wall_query = PhysicsRayQueryParameters3D.create(wall_check_origin, wall_check_end)
		wall_query.collision_mask = collision_mask
		var wall_result = get_world_3d().direct_space_state.intersect_ray(wall_query)
		if wall_result:
			# We're at the top edge – apply a finishing push
			var finishing_push = move_dir * 2.5
			linear_velocity.x += finishing_push.x
			linear_velocity.z += finishing_push.z
			# Also give a tiny upward nudge to clear the edge
			linear_velocity.y = max(linear_velocity.y, 2.5)
			climbing_stairs = false  # reset after push
			return

# Add this variable near your other state variables




var slope_stabilize_active = false

func apply_slope_stabilize():
	if not grounded or movement_blocked:
		slope_stabilize_active = false
		return
	
	footray.force_raycast_update()
	if not footray.is_colliding():
		slope_stabilize_active = false
		return
	
	var ground_normal = footray.get_collision_normal()
	var slope_angle_rad = acos(ground_normal.dot(Vector3.UP))
	var slope_angle_deg = rad_to_deg(slope_angle_rad)
	
	# Only on slopes > 5°, less than max walkable
	if slope_angle_deg > 5.0 or slope_angle_deg < 66.5:
		slope_stabilize_active = false
		return
	
	# Downhill direction (horizontal component, pointing down)
	var down_slope = Vector3(ground_normal.x, 0, ground_normal.z).normalized()
	if down_slope.length() < 0.01:
		return
	if ground_normal.y > 0:
		down_slope = -down_slope
	
	# Current downhill velocity
	var slide_vel = linear_velocity.dot(down_slope)
	
	# Player intent: how much they want to move downhill (using your existing 'direction')
	var downhill_intent = clamp(direction.dot(down_slope), 0.0, 1.0)
	
	# If player is sliding down and not intending to, cancel the slide gradually
	if slide_vel < -0.1 and downhill_intent < 0.2:
		# Remove the downhill component from velocity
		var correction = -down_slope * slide_vel
		linear_velocity += correction * 0.0675   # smooth, not instant
		slope_stabilize_active = true
	else:
		slope_stabilize_active = false










func _unhandled_input(event):
	if event is InputEventMouseMotion:
		var root_size = Vector2(get_tree().root.size.x,get_tree().root.size.y)
		var ratio = Vector2(1600.0, 900.0)/root_size
		var rel = event.relative/ratio
		relative = rel
		#addend = (((-event.relative.x*Globals.sens))*165000)



func mouse_input():
	var mouse_downscale = 1.0
	var base_sens = 0.125*mouse_downscale
	

	#base_sens = 0.3/Helpers.get_delta_resolve(false)*0.05*mouse_downscale * Engine.time_scale
	var delta = get_physics_process_delta_time()
	var delta_resolve = delta*0.05*mouse_downscale
	base_sens = 0.1/delta_resolve*0.00125*Engine.time_scale
	
	
	var sensitivity = clamp(base_sens,base_sens*0.125,base_sens*10.0)
	var fov = frcam.fov
	var zfov = cam.zfov
	var ofov = cam.ofov
	var zoom_factor = 1.0 - ((fov - zfov) / (ofov - zfov))
	var maxsens = sensitivity
	var minsens = sensitivity/8
	var sens = lerp(maxsens,minsens,zoom_factor)
	var yratiomp = 0.6
	var yratio = float(get_viewport().size.x)/float(get_viewport().size.y)
	
	
	
	headheight.rotation.y -= deg_to_rad(relative.x*sens)
	cam.rotation.x -= deg_to_rad(relative.y*sens*clamp(yratio*yratiomp,1.0,5.0))
	var limit = 60
	cam.rotation_degrees.x = clamp(cam.rotation_degrees.x,-89,79)
	
	relative.x = lerp(relative.x,0.0,1.0)
	relative.y = lerp(relative.y,0.0,1.0)
	


func process_movement():
	#movement_accelerate(0.5)
	#UNFUCK THE STUCK
	if footedframes>0:
		footedframes-=1
	else:
		footed = footing.is_colliding()
		footedframes=ofootedframes
	
	if !movement_blocked:
		input_dir = Input.get_vector("left", "right", "up", "down")
	else:
		input_dir = Vector2.ZERO
	
	if grounded:
		
		
		
		#EXTRA UNFUCKERY
		if input_dir.length()!=0 and linear_velocity.length() <= 0.016875:
			if unfucktimer>0.0:
				unfucktimer-=get_physics_process_delta_time()
			else:
				
				global_transform.origin.y+=jump_force*0.005
				unfucktimer = ounfucktimer
		
		
		if postjumptimer>0.0:
			postjumptimer-=get_physics_process_delta_time()
		
		if airmove.is_colliding() and footing.is_colliding():
			#print("STUCKMOVE")
			movement_accelerate(0.5)
			pass
	
	movement_accelerate(0.3)
	
	
	
	var jump = Input.is_action_pressed("jump") and !movement_blocked
	mvel = (linear_velocity*Vector3(1.0,0.0,1.0))
	
	
	
	var forward = headheight.transform.basis.z.normalized()
	var right= headheight.transform.basis.x.normalized()
	
	
	var dir = (forward * input_dir.y + right * input_dir.x) * float(!movement_blocked)
	direction = dir
	
	#direction.x = lerp(direction.x,dir.x,0.125)
	#direction.z = lerp(direction.z,dir.z,0.125)
	
	
	
	direction.y = 0  # We don't want to move vertically
	
	if grounded:
		if !direction:
			movement_stoppage(1.0)
			pass
	
	var sangle = clamp(rad_to_deg(slope_angle),1.0,90.0)
	if !slope_conditions():
		if sangle>90.0:
			movement_accelerate(1.0/sangle)
		else:
			movement_accelerate(1.0)
			
			
	
	
	
	
	if !slope_conditions(): #GLUE TO THE GROUND
		
		movement_stoppage_constant()
		
	
	
	#swimming
	if _is_underwater():
		proc_underwater_physics()
		var stamina = 1.0
		if jump and stamina>0:
			linear_velocity.y+=jump_force*0.0375
		if crouch:
			linear_velocity.y-=jump_force*0.0375
	else:
		proc_land_physics()
	
	#JUMPING
	
	if grounded:
		
		if jumptimer>0.0:
			jumptimer-=get_physics_process_delta_time()
		else:
			var frlength = global_transform.origin.distance_to(footray.get_collision_point())
			if jump and frlength<height/2 and rad_to_deg(slope_angle)<max_jumping_angle:
				var jump_normal = footray.get_collision_normal()
				#linear_velocity += jump_normal*jump_force
				linear_velocity.y=jump_force
				jumptimer = ojumptimer
				postjumptimer = opostjumptimer
			
		
		
	
	

func proc_underwater_physics():
	#gravity scale
	gravity_scale = 0.6
	
	#linear damp
	linear_damp = 6.0
	


func proc_land_physics():
	#gravity scale
	gravity_scale = default_gravity
	
	#linear damp
	linear_damp = 0.0
	


func _is_underwater():
	var result = false
	var height = -global_position.y-1.0
	var sealevel = 9999.0#64.0
	
	if height>sealevel:
		result = true
	#print("IS UNDERWATER: ",result," / HEIGHT: ",height," / SEALEVEL: ",sealevel)
	return result


func process_crouching():
	
	var obstructed = crouchray.is_colliding()
	altcrouch = crouching and obstructed
	var crouchinput = Input.is_action_pressed("crouch") and !movement_blocked and !is_seated
	var crouchvec = crouchinput or (altcrouch) #ALTCROUCH FOR STUCK FIX
	#if crouchvec:
		#crouch = !crouch
	crouch = crouchvec
	if is_seated:
		crouch = false
	
	#HARD CODED CROUCHRAY SIZE FOR OPTIMAL FUNCTIONALITY
	crouchray.shape.radius = 0.225
	crouchray.shape.height = 0.8
	crouchray.target_position.y = currentheight/1.75
	crouchray.transform.origin.y = 0.5#currentheight/4
	
	
	if crouch:
		update_player_shape(height/2,width,stepsize,stepheading)
		crouching = true
	else:
		if !obstructed:
			update_player_shape(height,width,stepsize,stepheading)
			crouching = false
	
	if (!crouch) and !obstructed:
		update_player_shape(height,width,stepsize,stepheading)
		crouching = false
	
	
	



func modulate_speeds():
	#WALKING,JOGGING,SPRINTING,CROUCHING, GETTING HIT/WOUNDED,
	# POWERUPS/DRUG EFFECTS TO SPEED, ETC
	if grounded:
		if landingtimer>0.0:
			landingtimer-=get_physics_process_delta_time()
		
	else:
		landingtimer = olandingtimer
	
	
	var sprint = Input.is_action_pressed("sprint") and grounded and landingtimer<=0.0 and !movement_blocked
	sprinting = sprint and !stamina_locked
	
	
	
	if Input.is_action_just_pressed("walk toggle") and !movement_blocked:
		walk_toggle=!walk_toggle
	
	var walkval = float(walk_toggle)*walking_slowness
	if speed_limit:
		walkval = 1.0*walking_slowness
	
	var walk_scale = clamp(walkval,1.0,walking_slowness)
	
	var sprintval = float(sprinting)*sprint_speed
	var sprint_scale = clamp(sprintval,1.0,sprint_speed)
	
	
	var crouchval = float(crouching)*crouch_slowness
	var crouch_scale = clamp(crouchval,1.0,crouch_slowness)
	
	var itspd = 0.0
	
	#DO THE MULTIPLICATIONS
	if !crouching:
		if sprinting and !speed_limit:
			
			itspd=ospeed*sprint_scale #WE SPRINT
			
			
		else:
			if walk_toggle or speed_limit:
				itspd = ospeed/walk_scale #WE WALK
			else:
				itspd = ospeed #WE JOG
	else:
		itspd = ospeed/crouch_scale
	
	tspd = lerp(tspd,itspd,0.25)
	
	
	
	#SLOPE CROUCH FIX
	#if crouching or walk_toggle:
		#var sa = rad_to_deg(slope_angle)
		#var savec = clamp(sa,1.0,1.5)
		##print(savec)
		#SPEED+=((tspd*savec)-SPEED)*(0.0625)
	#else:
		#SPEED+=((tspd)-SPEED)*(0.0625)
	
	#FUCK IT LETS JUST MOVE 
	var temp_speed_mp = 1.0/32.0
	SPEED+=((tspd)-SPEED)*(temp_speed_mp)
	
	



func slope_conditions():
	var too_steep
	
	var raypos = footray.get_collision_point()
	var raynormal = footray.get_collision_normal()
	
	var smmvec = float(!crouch)+1.0
	var slpmxvec = 85.0/smmvec
	var slopemax = clamp(slpmxvec,22.5,55.0)  # in degrees.
	#print("SLOPEMAX: ",slopemax," / SMMVEC: ", smmvec)
	#slopemax = 0.0
	
	#slope_angle = lerp_angle(slope_angle,(acos(raynormal.dot(Vector3(0.0, 1.0, 0.0)))),0.0625)
	slope_angle = (acos(raynormal.dot(Vector3(0.0, 1.0, 0.0))))
	too_steep = slope_angle > deg_to_rad(slopemax)
	
	
	var result = too_steep
	return result








func get_movement():
	
	var result
	var vel = mvel.length()
	
	if vel<ospeed*25.0:
		#MOVING WITH INPUT
		result = direction
		moving = 2
		#print(result)
		return result.normalized()
	else:
		#MOVING WITH SLIDE
		result = mvel
		moving = 1
		#print(result)
		return result.normalized()
	
	
	


func movement_stoppage_constant():
	
	#IF NO KB INPUT AND VELOCITY <ospeed/50.0
	#FORCE THE VELOCITY TO STAY ZERO
	
	
	#force_update_transform()
	#footing.force_update_transform()
	#footing.force_shapecast_update()
	var condition = (!direction
	and mvel.length()<ospeed/8.0
	and footray.is_colliding()
	and linear_velocity.y<0.125
	and footing.is_colliding())
	
	axis_lock_linear_x = condition
	axis_lock_linear_z = condition
	
	
	var altcondition = !direction and mvel.length()<ospeed/8.0 and grounded
	if altcondition:
		#print("ALTCONDITION")
		altconditionmultiplier+=(8.0-altconditionmultiplier)*0.0005
		movement_stoppage(altconditionmultiplier)
	else:
		altconditionmultiplier=lerp(altconditionmultiplier,0.0,0.05*0.5)
	
	

func movement_stoppage(input_multiplier):
	if postjumptimer<=0.0:
		
		linear_velocity.x+=(0-linear_velocity.x)*((stoppage*input_multiplier))
		linear_velocity.z+=(0-linear_velocity.z)*((stoppage*input_multiplier))
		#print("RAN STOPPAGE")
	


func movement_accelerate(input_multiplier):
	if mvel.length()<SPEED and get_movement():
		linear_velocity.x += (direction.x * SPEED)*(accel)*input_multiplier
		linear_velocity.z += (direction.z * SPEED)*(accel)*input_multiplier
	
	
	if !mvel.length()<SPEED:
		movement_stoppage(1.0)
	
	if get_movement():
		movement_stoppage(0.125)
	


func _is_on_floor():
	footray.force_raycast_update()
	var boolean = footray.is_colliding() or is_seated
	
	
	return boolean


func update_player_shape(height,width,stepsize,stepheading):
	
	#PUT IT IN A FUCKING LOOP SO IT CANT MISS
	
	
	
	for i in 2:
		stepsize = clamp(stepsize,0.0,height)
		
		var tstepsize = stepsize*0.25
		var lowerheightadd = 0.5
		var lbheight = lowerbody.shape.height
		var lbwidth = lowerbody.shape.radius
		var lowerbodytransform =((height/2)+lowerheightadd*0.5)
		
		
		lowerbody.transform.origin.y = lowerbodytransform+0.05
		upperbody.transform.origin.y = (lowerbody.transform.origin.y+stepsize*0.5)
		
		
		lowerbody.shape.height = (height+lowerheightadd)
		upperbody.shape.height = (lbheight-(stepsize))
		
		upperbody.shape.radius = width*2.5
		lowerbody.shape.radius = width
		
		footray.transform.origin.y = lowerbody.transform.origin.y*0.5
		footray.target_position.y = -lowerbody.transform.origin.y*1.95
		
		airmove.shape.height = lowerbody.shape.height
		airmove.shape.radius = upperbody.shape.radius
		airmove.transform.origin = lowerbody.transform.origin
		
		
		currentheight = height
		
		if !crouching:
			cam.position.y = 0.0
		else:
			cam.position.y = -height*0.5
		
	
	
	























##
