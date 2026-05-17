extends ColorRect


func _process(delta: float) -> void:
	proc_crosshair_velocity()
	
	
	


func proc_crosshair_velocity():
	var cvel = Helpers.get_crosshair_velocity()*0.125
	var norm = clamp(cvel / 25.0, 0.005, 1.0) # normalize to 0..1
	var norm_height = norm*0.1
	var norm_width = norm*0.05
	var norm_height_pow = pow(norm_height,1.1)
	var norm_width_pow = pow(norm_width,1.5)
	material.set("shader_parameter/line_offset", norm*0.2)
	material.set("shader_parameter/line_half_height", norm_height_pow)
	material.set("shader_parameter/line_half_width", norm_width_pow)




















###
