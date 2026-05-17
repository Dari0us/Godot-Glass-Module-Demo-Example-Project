extends Camera3D









func _process(delta: float) -> void:
	var pcam = get_parent().get_parent().get_parent()
	transform = pcam.global_transform
	pass
