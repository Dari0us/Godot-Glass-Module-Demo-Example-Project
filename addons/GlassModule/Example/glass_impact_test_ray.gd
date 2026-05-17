## glass_impact_test_ray.gd
extends RayCast3D

@export var max_penetration: int = 4 # Maximum number of glass panels a single shot can pierce

func _process(_delta: float) -> void:
	proc_fire()

func proc_fire() -> void:
	if Input.is_action_just_pressed("fire"):
		proc_hitscan()

func proc_hitscan() -> void:
	
	var hit_objects: Array[CollisionObject3D] = []
	var panels_pierced: int = 0
	
	while true:
		#stop if we're past penetration limit.
		if panels_pierced >= max_penetration:
			break
			
		force_raycast_update()
		
		if not is_colliding():
			break #nothing was hit, skip entirely.
			
		var col = get_collider()
		var colpos = get_collision_point()
		var shot_dir = -global_basis.z
		#print(shot_dir)
		if col is CollisionObject3D and col.get_collision_layer_value(32):
			var glass: GlassModule = col.get_parent()
			var vel_mp = 1.375
			if not glass.first_impact_done:
				glass.add_impact_point(colpos,shot_dir,vel_mp)
				break #first impact stops the bullet entirely
			else:
				glass.add_impact_point(colpos,shot_dir,vel_mp)
				panels_pierced += 1 
				
				add_exception(col)
				hit_objects.append(col)
		else:
			#no glass was hit, skip the cast.
			break
			
	#clear exceptions for the next hitscan
	for obj in hit_objects:
		remove_exception(obj)
