#motion_blur.gd

extends MeshInstance3D

var cam_pos_prev = Vector3()
var cam_rot_prev = Vector3()

func _process(_delta):
	var cam = Helpers.get_active_camera()
	if !cam: return

	var curr = cam.global_rotation

	var diff_x = angle_difference(curr.x, cam_rot_prev.x)
	var diff_y = angle_difference(curr.y, cam_rot_prev.y)

	material_override.set_shader_parameter("screen_motion", Vector2(diff_y, diff_x))
	cam_rot_prev = curr
