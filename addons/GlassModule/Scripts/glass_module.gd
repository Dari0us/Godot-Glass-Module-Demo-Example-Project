@tool
extends MeshInstance3D
class_name GlassModule

## Grid resolution (8×8 = 64 cells)
@export var grid_resolution : int = 8

## Glass dimensions in local units (applied as transform scale)
@export var glass_size : Vector2 = Vector2(1.0, 1.0):
	set(val):
		glass_size = val
		_update_scale()
		_update_grid()

## Base cell size for the fracture pattern (passed to shader)
@export var cell_size : float = 0.675
const crack_width = 0.002

## Custom glass material – will be duplicated and made unique
@export var base_material : Material:
	set(val):
		base_material = val
		_apply_material()

## Show debug grid of cells
@export var debug_draw : bool = true:
	set(val):
		debug_draw = val
		if debug_grid:
			debug_grid.visible = val

## Extra radius (in grid cells) to always deactivate around the hit cell.
## 0 = single cell only, 1 = hit + immediate neighbours, etc.
@export var impact_cluster_radius : int = 0

## How many cell layers from the border count as "edge" (attached to frame).
const edge_depth : int = 1

## Number of cells to deactivate per frame during staggered shattering.
const deactivations_per_frame : int = 3

const hit_resilience = 3
const edge_hit_extents = 7          # how far an edge hit reaches surrounding cells

## Time in seconds for a new impact to grow from 0 to full radius.
const impact_growth_time : float = 0.075

# ------------------------------------------------------------
#  Signals
# ------------------------------------------------------------
signal cell_deactivated(cell_index : int, world_position : Vector3)

# ------------------------------------------------------------
#  Internal grid (fixed set of points, never cleared)
# ------------------------------------------------------------
class Cell:
	var local_pos : Vector3   # position in unit‑quad space (-0.5..0.5)
	var active : bool = true

var grid_cells : Array[Cell] = []               # the raw grid array
var dynamic_impact_radius : float = 0.5

# New active impacts with per‑impact radius multiplier (w)
var active_impacts : PackedVector4Array = PackedVector4Array()
var impacts_dirty : bool = false

# Debug mesh
var debug_grid : MultiMeshInstance3D = null
var debug_mesh : BoxMesh = null

# The collision body (auto‑created if missing)
var staticbody : StaticBody3D = null
var first_impact_done : bool = false
var impact_count : int = 0

# Edge‑hit tracking & resilience
var edge_hit_occurred : bool = false
var edge_shatter_triggered : bool = false
var resilience_shatter_done : bool = false

# Staggered deactivation
var pending_deactivations : Array[int] = []
var needs_post_process : bool = false

# Body interaction area (auto‑created)
var body_area : Area3D = null

const MAX_CELLS = 64
const MAX_IMPACTS = 64

func _ready() -> void:
	if not Engine.is_editor_hint():
		prep_glass()
	else:
		_reset_grid()
		_update_scale()
		_compute_dynamic_radius()
		_create_debug_grid()
		_update_debug_grid()
	set_process(true)

func _process(delta) -> void:
	# --- Animate impact growth ---
	if not active_impacts.is_empty():
		var changed = false
		for i in active_impacts.size():
			var v = active_impacts[i]
			if v.w < 1.0:
				v.w = min(v.w + delta / impact_growth_time, 1.0)
				active_impacts[i] = v
				changed = true
		if changed:
			impacts_dirty = true

	# --- Staggered cell deactivation ---
	if not pending_deactivations.is_empty():
		var batch = mini(deactivations_per_frame, pending_deactivations.size())
		for _i in range(batch):
			var idx = pending_deactivations.pop_front()
			if idx >= 0 and idx < grid_cells.size() and grid_cells[idx].active:
				grid_cells[idx].active = false
				# Emit signal for each cell that actually gets deactivated
				cell_deactivated.emit(idx, global_transform * grid_cells[idx].local_pos)

				# Add as a new impact that will grow from zero
				var wp = global_transform * grid_cells[idx].local_pos
				active_impacts.append(Vector4(wp.x, wp.y, wp.z, 0.0))
				impacts_dirty = true

		if pending_deactivations.is_empty() and needs_post_process:
			needs_post_process = false

	# --- Update shader if any impact data changed ---
	if impacts_dirty:
		_update_shader_arrays()
		impacts_dirty = false

	# --- Debug grid ---
	if debug_draw:
		_update_debug_grid()

	# --- Body interaction (unchanged) ---
	if first_impact_done and body_area:
		for body in body_area.get_overlapping_bodies():
			if body.linear_velocity != null:
				if body.linear_velocity.length() > 0.05:
					var offset = Vector3.ZERO
					var vel_extra = 0.125
					var vel = body.linear_velocity * Vector3(vel_extra,vel_extra*0.5,vel_extra)
					var vel_mp = 2.5
					if body.height != null:
						offset = Vector3(0.0, body.height * 0.5, 0.0)
						add_impact_point(body.global_transform.origin + offset,vel,vel_mp)
						add_impact_point(body.global_transform.origin + (offset * 2.0),vel,vel_mp)
					else:
						add_impact_point(body.global_transform.origin + offset,vel,vel_mp)



var impact_dir := Vector3.ZERO
var velocity_mp := 1.0

## Maximum number of active particle instances allowed at once.
var max_particle_instances : int = 5

var active_particle_count : int = 0

func add_particles(world_pos: Vector3):
	
	if active_particle_count >= max_particle_instances:
		return  # skip spawning
	active_particle_count += 1
	
	# Early exit for post‑shatter resilience
	if (resilience_shatter_done or edge_shatter_triggered) and impact_count > hit_resilience:
		return
	
	# Duplicate the template particle node (which already has its own draw pass)
	var glass_particles: GPUParticles3D = glass_particle_sample.duplicate()
	add_child(glass_particles)
	
	glass_particles.finished.connect(
			func():glass_particles.queue_free())
		
	
	glass_particles.finished.connect(
			func():active_particle_count -= 1)
		
	
	glass_particles.global_position = world_pos
	# Duplicate the process material for this specific emission
	var proc_mat: ParticleProcessMaterial = glass_particle_process_mat.duplicate()
	glass_particles.process_material = proc_mat
	
	
	const BASE_SPEED: float = 1.5
	proc_mat.spread = 15.0/pow(cell_size,2.0)*2.5
	proc_mat.initial_velocity_min = BASE_SPEED*0.5*velocity_mp
	proc_mat.initial_velocity_max = BASE_SPEED*1.25*velocity_mp
	
	proc_mat.direction = glass_particles.global_transform.basis.inverse() * impact_dir * Vector3(0.75,0.5,1.0)
	proc_mat.direction.y = 0.05
	
	
	
	glass_particles.emitting = true





func add_impact_point(world_pos : Vector3,impact_direction: Vector3 = Vector3.ZERO, velocity_multiplier: float = 1.0) -> void:
	
	impact_dir = impact_direction
	velocity_mp = velocity_multiplier
	if glass_particle_box_collider:
		glass_particle_box_collider.queue_free()
		await get_tree().physics_frame
	
	if not first_impact_done and staticbody:
		first_impact_done = true
		staticbody.set_collision_layer_value(1, false)


	var local_pos = global_transform.affine_inverse() * world_pos

	var nearest_idx = -1
	var nearest_dist2 = INF
	for i in grid_cells.size():
		var d2 = grid_cells[i].local_pos.distance_squared_to(local_pos)
		if d2 < nearest_dist2:
			nearest_dist2 = d2
			nearest_idx = i

	if nearest_idx == -1 or not grid_cells[nearest_idx].active:
		return

	var was_strict_edge = _is_strict_edge_cell(nearest_idx)

	# --- Second strict edge hit → big shatter (once) ---
	if was_strict_edge and edge_hit_occurred and not edge_shatter_triggered:
		edge_shatter_triggered = true
		for i in grid_cells.size():
			if grid_cells[i].active and not _is_edge_cell(i):
				_queue_deactivation(i)

	if was_strict_edge and not edge_hit_occurred:
		edge_hit_occurred = true

	# ----- Deactivate the hit cell instantly -----
	if grid_cells[nearest_idx].active:
		grid_cells[nearest_idx].active = false
		# Emit signal for the primary hit
		cell_deactivated.emit(nearest_idx, global_transform * grid_cells[nearest_idx].local_pos)
		play_glass_impact_sound()
		# Add as a growing impact (w=0 → 1 over time)
		var wp = global_transform * grid_cells[nearest_idx].local_pos
		active_impacts.append(Vector4(wp.x, wp.y, wp.z, 0.0))
		impacts_dirty = true

	# ----- Cluster radius (queue) -----
	if impact_cluster_radius > 0:
		var extras = _collect_extra_neighbours(nearest_idx, impact_cluster_radius, false)
		for idx in extras:
			_queue_deactivation(idx)

	# ----- Extra shatter on strict edge hit (queue, skip other strict edges) -----
	if was_strict_edge and not edge_shatter_triggered:
		var extras = _collect_extra_neighbours(nearest_idx, edge_hit_extents, true)
		for idx in extras:
			_queue_deactivation(idx)

	# ----- Resilience shatter (queue) -----
	if impact_count + 1 == hit_resilience and not resilience_shatter_done:
		resilience_shatter_done = true
		edge_hit_occurred = true
		edge_shatter_triggered = true
		
		for i in grid_cells.size():
			if grid_cells[i].active and not _is_edge_cell(i):
				_queue_deactivation(i)

	impact_count += 1
	needs_post_process = true

	# Immediate visual update (growing from 0 will show nothing until next frame,
	# but the discard based on radius will only start after w grows – this is fine)
	# No need to rebuild full array – _process will handle shader update via impacts_dirty

	_update_debug_grid()

# ------------------------------------------------------------
#  Initialisation
# ------------------------------------------------------------
func prep_glass() -> void:
	prep_signals()
	prep_mesh()
	prep_material()
	
	_ensure_static_body()
	_ensure_body_area()
	_update_scale()
	_reset_grid()
	_compute_dynamic_radius()
	_create_debug_grid()
	_update_debug_grid()
	_update_shader_arrays()
	prep_particles()

func prep_signals():
	connect("cell_deactivated",_on_cell_deactivated)


##HARD DEFINED SFX
var sfx_impact_large1 = load("res://addons/GlassModule/Resources/Audio/Glass/GlassImpact1.ogg")
var sfx_impact_large2 = load("res://addons/GlassModule/Resources/Audio/Glass/GlassImpact2.ogg")
var sfx_impact_large3 = load("res://addons/GlassModule/Resources/Audio/Glass/GlassImpact3.ogg")
var sfx_impact_large4 = load("res://addons/GlassModule/Resources/Audio/Glass/GlassImpact4.ogg")
var sfx_impact_large5 = load("res://addons/GlassModule/Resources/Audio/Glass/GlassImpact5.ogg")

var sfx_impact_fine = load("res://addons/GlassModule/Resources/Audio/Glass/GlassImpactFine.ogg")

var sfx_impact_small = load("res://addons/GlassModule/Resources/Audio/Glass/GlassImpactSmall.ogg")


func play_glass_impact_sound():
	var large = [sfx_impact_large1,sfx_impact_large2,sfx_impact_large3,sfx_impact_large4,sfx_impact_large5].pick_random()
	var fine = sfx_impact_fine
	var small = sfx_impact_small
	
	var targetsound = fine #start by defaulting with fine as a middle ground
	
	var volmp = 1.0
	if !first_impact_done:
		targetsound = large
		volmp = 1.0
	else:
		if impact_count>hit_resilience-1:
			targetsound = small
			volmp = 0.1125*0.5
		else:
			targetsound = fine
			volmp = 0.3375*0.5
	
	
	
	
	var audioplayer := AudioStreamPlayer3D.new()
	audioplayer.stream = targetsound
	
	
	
# -- 2. Compute deterministic pitch offset --
	var base_pitch := 1.0

	# Glass size influence: larger glass -> lower pitch; smaller -> higher.
	# glass_size is a Vector2, e.g. (1.0, 1.0). Use its length.
	var glass_len := glass_size.length()
	# Map glass_len from a typical range [0.5, 3.0] to an offset [-0.25, 0.25]
	# Adjust the range to fit your actual glass sizes.
	var glass_min := 0.5
	var glass_max := 3.0
	var glass_offset := remap(glass_len, glass_min, glass_max, 0.25, -0.25)
	glass_offset = clamp(glass_offset, -0.25, 0.25)
	base_pitch += glass_offset

	# Cell size influence: if cell_size < 0.55, add a small positive offset.
	if cell_size < 0.55:
		base_pitch += 0.1

	# -- 3. Add random Gaussian deviation --
	var stddev := 0.3375
	var rand_offset := randfn(0.0, stddev)   # Gaussian with mean 0, stddev 0.125

	# Overall pitch = base_pitch + random deviation
	var pitch := base_pitch + rand_offset

	# Clamp final pitch to [0.7, 1.3]
	pitch = clamp(pitch, 0.7, 1.3)*0.8
	
	audioplayer.pitch_scale = clamp(pitch/glass_size.length()*5.0,0.375,1.25)
	audioplayer.panning_strength = 0.225
	audioplayer.volume_linear = 1.0*volmp
	audioplayer.max_db = linear_to_db(audioplayer.volume_linear*2.0)
	audioplayer.attenuation_filter_cutoff_hz = 22500.0
	
	add_child(audioplayer)
	audioplayer.play()
	
	
	
	
	pass




func _on_cell_deactivated(cell_id:int,world_pos:Vector3):
	add_particles(world_pos)

func prep_mesh() -> void:
	if mesh == null:
		var qm = QuadMesh.new()
		qm.size = Vector2(1.0, 1.0)
		mesh = qm

func prep_material() -> void:
	if base_material != null:
		_apply_material()
	elif material_override == null:
		var shader = load("res://addons/GlassModule/Resources/glass_shaderV2.gdshader")
		if shader:
			var mat = ShaderMaterial.new()
			mat.shader = shader
			material_override = mat


var glass_particle_sample := GPUParticles3D.new()
var glass_particle_process_mat : ParticleProcessMaterial = null
var glass_particle_draw_pass : Mesh = null
var glass_particle_shard_mat : ShaderMaterial = null
var glass_particle_box_collider := GPUParticlesCollisionBox3D.new()
var glass_debug_box := MeshInstance3D.new()

func prep_particles():
	## COLLISIONS
	glass_particle_box_collider.size = Vector3(1.0,1.0,0.01)
	add_child(glass_particle_box_collider)
	
	## grab a unique sample for the shard particle process mat, so each glass panel will have a unique one, for per-glass specifics.
	glass_particle_process_mat = load("res://addons/GlassModule/Resources/ShardParticleProcessMaterial.tres").duplicate()
	## we only really want to change the particle spawn bounds, in the process mat.
	glass_particle_process_mat.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	glass_particle_process_mat.emission_box_extents = Vector3(dynamic_impact_radius*0.3375,dynamic_impact_radius*0.3375,0.0)
	
	## shard shader mat is already unique duped by the dupliacte(true) call
	glass_particle_draw_pass = load("res://addons/GlassModule/Resources/ShardParticlePass.tres").duplicate(true)
	glass_particle_shard_mat = glass_particle_draw_pass.surface_get_material(0)
	
	glass_particle_sample.emitting = false
	var amount_formula = 2/cell_size*dynamic_impact_radius*2.0
	if cell_size>=0.675:
		amount_formula = 16
	glass_particle_sample.amount = clamp(amount_formula,7,12)*4.0
	glass_particle_sample.lifetime = 4.0
	glass_particle_sample.one_shot = true
	glass_particle_sample.speed_scale = 1.125
	glass_particle_sample.explosiveness = 1.0
	glass_particle_sample.fixed_fps = 30
	glass_particle_sample.interpolate = true
	
	glass_particle_sample.collision_base_size = 0.1
	
	glass_particle_sample.transform_align = GPUParticles3D.TRANSFORM_ALIGN_DISABLED
	glass_particle_sample.process_material = glass_particle_process_mat
	
	glass_particle_sample.draw_pass_1 = glass_particle_draw_pass
	
	#glass_particle_shard_mat.set_shader_parameter("cell_size",clamp(get_cell_size()*1.375,0.475,3.0))
	glass_particle_shard_mat.set_shader_parameter("cell_size",get_cell_size())
	glass_particle_shard_mat.set_shader_parameter("crack_width",crack_width)



func _ensure_static_body() -> void:
	for child in get_children():
		if child is StaticBody3D:
			staticbody = child
			break

	if not staticbody:
		staticbody = StaticBody3D.new()
		staticbody.name = "StaticBody"
		add_child(staticbody)
		var col_shape = CollisionShape3D.new()
		col_shape.name = "CollisionShape"
		var box = BoxShape3D.new()
		box.size = Vector3(1.0, 1.0, 0.01)
		col_shape.shape = box
		staticbody.add_child(col_shape)

	staticbody.set_collision_layer_value(1, true)
	staticbody.set_collision_layer_value(32, true)
	first_impact_done = false

func _ensure_body_area() -> void:
	for child in get_children():
		if child is Area3D and child.name == "BodyArea":
			body_area = child
			break

	if not body_area:
		body_area = Area3D.new()
		body_area.name = "BodyArea"
		body_area.collision_layer = 0
		body_area.set_collision_mask_value(1, false)
		body_area.set_collision_mask_value(5, true)
		add_child(body_area)
		var col_shape = CollisionShape3D.new()
		col_shape.name = "AreaShape"
		var box = BoxShape3D.new()
		box.size = Vector3(1.0, 1.0, 0.1)
		col_shape.shape = box
		body_area.add_child(col_shape)

# ------------------------------------------------------------
#  Grid management
# ------------------------------------------------------------
func _reset_grid() -> void:
	grid_cells.clear()
	for j in grid_resolution:
		for i in grid_resolution:
			var c = Cell.new()
			c.local_pos = Vector3(
				remap(i, 0, grid_resolution - 1, -0.5, 0.5),
				remap(j, 0, grid_resolution - 1, -0.5, 0.5),
				0.0
			)
			c.active = true
			grid_cells.append(c)
	active_impacts.clear()
	impacts_dirty = true
	impact_count = 0
	edge_hit_occurred = false
	edge_shatter_triggered = false
	resilience_shatter_done = false
	pending_deactivations.clear()
	needs_post_process = false

func _update_grid() -> void:
	if glass_size != Vector2.ZERO and not Engine.is_editor_hint():
		_update_scale()
	if grid_cells.is_empty():
		_reset_grid()
	else:
		var idx = 0
		for j in grid_resolution:
			for i in grid_resolution:
				grid_cells[idx].local_pos = Vector3(
					remap(i, 0, grid_resolution - 1, -0.5, 0.5),
					remap(j, 0, grid_resolution - 1, -0.5, 0.5),
					0.0
				)
				idx += 1
	_compute_dynamic_radius()
	_update_shader_arrays()
	_update_debug_grid()

func _update_scale() -> void:
	scale = Vector3(glass_size.x, glass_size.y, 1.0)

# ------------------------------------------------------------
#  Dynamic impact radius
# ------------------------------------------------------------
func _compute_dynamic_radius() -> void:
	var cell_world_size = max(glass_size.x, glass_size.y) / float(grid_resolution)
	dynamic_impact_radius = cell_world_size * 2.0

# ------------------------------------------------------------
#  Grid helpers
# ------------------------------------------------------------
func _is_strict_edge_cell(idx : int) -> bool:
	var x = idx % grid_resolution
	var y = idx / grid_resolution
	return x == 0 or x == grid_resolution - 1 or y == 0 or y == grid_resolution - 1

func _is_edge_cell(idx : int) -> bool:
	var x = idx % grid_resolution
	var y = idx / grid_resolution
	var min_dist = min(x, y, grid_resolution - 1 - x, grid_resolution - 1 - y)
	return min_dist <= edge_depth

func _get_4_neighbours(idx : int) -> Array[int]:
	var x = idx % grid_resolution
	var y = idx / grid_resolution
	var neighbours : Array[int] = []
	if x > 0: neighbours.append(idx - 1)
	if x < grid_resolution - 1: neighbours.append(idx + 1)
	if y > 0: neighbours.append(idx - grid_resolution)
	if y < grid_resolution - 1: neighbours.append(idx + grid_resolution)
	return neighbours

func _collect_extra_neighbours(center_idx : int, radius : int, skip_strict_edges : bool = false) -> Array[int]:
	var result : Array[int] = []
	var cx = center_idx % grid_resolution
	var cy = center_idx / grid_resolution
	for j in grid_resolution:
		for i in grid_resolution:
			var idx = j * grid_resolution + i
			if idx == center_idx: continue
			if not grid_cells[idx].active: continue
			if skip_strict_edges and _is_strict_edge_cell(idx):
				continue
			var dist = abs(i - cx) + abs(j - cy)
			if dist <= radius:
				result.append(idx)
	return result

func _queue_deactivation(idx : int) -> void:
	if idx < 0 or idx >= grid_cells.size():
		return
	if not grid_cells[idx].active:
		return
	if idx in pending_deactivations:
		return
	pending_deactivations.append(idx)

# ------------------------------------------------------------
#  Debug grid (unchanged)
# ------------------------------------------------------------
func _create_debug_grid() -> void:
	if debug_grid:
		debug_grid.queue_free()
		debug_grid = null

	debug_mesh = BoxMesh.new()
	debug_mesh.size = Vector3(0.04, 0.04, 0.04)

	var mm = MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.mesh = debug_mesh
	mm.instance_count = grid_cells.size()

	debug_grid = MultiMeshInstance3D.new()
	debug_grid.multimesh = mm
	debug_grid.visible = debug_draw
	add_child(debug_grid)

func _update_debug_grid() -> void:
	if not debug_grid or grid_cells.is_empty():
		return
	var mm = debug_grid.multimesh
	if mm.instance_count != grid_cells.size():
		mm.instance_count = grid_cells.size()

	for i in grid_cells.size():
		var cell = grid_cells[i]
		var t = Transform3D(Basis(), cell.local_pos)
		mm.set_instance_transform(i, t)
		var col = Color.GREEN if cell.active else Color.RED
		mm.set_instance_color(i, col)

# ------------------------------------------------------------
#  Shader communication
# ------------------------------------------------------------

func get_cell_size():
	return cell_size * 0.3375

func _update_shader_arrays() -> void:
	var mat = material_override
	if mat is ShaderMaterial:
		# Trim if we exceed 64 impacts
		while active_impacts.size() > MAX_IMPACTS:
			active_impacts.remove_at(0)  # discard oldest

		mat.set_shader_parameter("impact_points", active_impacts)
		mat.set_shader_parameter("impact_count", active_impacts.size())
		mat.set_shader_parameter("impact_radius", dynamic_impact_radius * 1.25)
		mat.set_shader_parameter("cell_size", get_cell_size())
		mat.set_shader_parameter("crack_width", crack_width)

# ------------------------------------------------------------
#  Material duplication
# ------------------------------------------------------------
func _apply_material() -> void:
	if base_material:
		var unique_mat = base_material.duplicate()
		material_override = unique_mat
