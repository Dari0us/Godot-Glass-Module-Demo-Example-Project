extends Label



func _process(delta: float) -> void:
	var f = Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0
	text = str(f) + " ms / " + "fps: " + str(Engine.get_frames_per_second())
