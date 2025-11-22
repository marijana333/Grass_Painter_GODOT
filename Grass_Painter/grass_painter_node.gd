@tool
extends Node

@export var placement_indicator: Area3D
@export var multi_mesh: MultiMeshInstance3D
@export var painting_mode: bool = false
@export var grass_positions: Array[Vector3] = []
@export var clear_grass: bool = false : set = _clear_grass
@export var delete_last: bool = false : set = _delete_last_grass

# Scale controls
@export_range(0.1, 2.0, 0.1) var min_scale: float = 0.2
@export_range(0.1, 2.0, 0.1) var max_scale: float = 1.0
@export var randomize_scales_button: bool = false : set = _randomize_scales

# Rotation controls
@export_range(0, 360, 1) var min_rotation: float = 0.0
@export_range(0, 360, 1) var max_rotation: float = 360.0
@export var randomize_rotation_button: bool = false : set = _randomize_rotation

# Store normals for slope alignment
@export var grass_normals: Array[Vector3] = []
# Store scales for each instance
@export var grass_scales: Array[float] = []
# Store rotations for each instance
@export var grass_rotations: Array[float] = []

var escape_was_pressed: bool = false
var mouse_was_pressed: bool = false

func _ready():
	if Engine.is_editor_hint():
		print("Grass positions loaded: ", grass_positions.size())
		_update_multimesh_from_saved_positions()

func _update_multimesh_from_saved_positions():
	if multi_mesh and multi_mesh.multimesh:
		multi_mesh.multimesh.instance_count = grass_positions.size()
		for i in grass_positions.size():
			var transform = Transform3D()
			
			# Align the grass to the terrain normal
			if i < grass_normals.size():
				var up = grass_normals[i]
				var right = up.cross(Vector3.FORWARD)
				if right.length_squared() < 0.01:
					right = up.cross(Vector3.RIGHT)
				right = right.normalized()
				var forward = right.cross(up).normalized()
				
				transform.basis = Basis(right, up, forward)
			
			# Apply stored rotation
			if i < grass_rotations.size():
				var normal = grass_normals[i] if i < grass_normals.size() else Vector3.UP
				transform.basis = transform.basis.rotated(normal, grass_rotations[i])
			
			# Apply stored scale
			if i < grass_scales.size():
				transform.basis = transform.basis.scaled(Vector3.ONE * grass_scales[i])
			
			# Apply position
			transform.origin = grass_positions[i]
			
			multi_mesh.multimesh.set_instance_transform(i, transform)

func _process(delta):
	if not Engine.is_editor_hint() or not painting_mode or not placement_indicator:
		return
	
	_update_placement_from_mouse()
	
	if Input.is_key_pressed(KEY_ESCAPE):
		if not escape_was_pressed:
			painting_mode = false
			escape_was_pressed = true
	else:
		escape_was_pressed = false
	
	if Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT):
		if not mouse_was_pressed:
			_place_grass()
			mouse_was_pressed = true
	else:
		mouse_was_pressed = false

func _update_placement_from_mouse():
	var viewport = get_viewport()
	var mouse_pos = viewport.get_mouse_position()
	var camera = EditorInterface.get_editor_viewport_3d(0).get_camera_3d()
	
	if camera:
		var ray_origin = camera.project_ray_origin(mouse_pos)
		var ray_end = ray_origin + camera.project_ray_normal(mouse_pos) * 1000
		
		var space_state = camera.get_world_3d().direct_space_state
		var query = PhysicsRayQueryParameters3D.create(ray_origin, ray_end)
		var collision = space_state.intersect_ray(query)
		
		if collision:
			placement_indicator.global_position = collision.position

func _place_grass():
	if not multi_mesh or not multi_mesh.multimesh:
		return
	
	if not placement_indicator:
		return
	
	var world_pos = placement_indicator.global_position
	var local_point = multi_mesh.to_local(world_pos)
	grass_positions.append(local_point)
	
	# Get terrain normal and store it
	var viewport = get_viewport()
	var mouse_pos = viewport.get_mouse_position()
	var camera = EditorInterface.get_editor_viewport_3d(0).get_camera_3d()
	
	var terrain_normal = Vector3.UP  # Default to up
	if camera:
		var ray_origin = camera.project_ray_origin(mouse_pos)
		var ray_end = ray_origin + camera.project_ray_normal(mouse_pos) * 1000
		var space_state = camera.get_world_3d().direct_space_state
		var query = PhysicsRayQueryParameters3D.create(ray_origin, ray_end)
		var collision = space_state.intersect_ray(query)
		if collision:
			terrain_normal = collision.normal
	
	grass_normals.append(terrain_normal)
	
	# Store default scale and rotation (1.0 and 0.0)
	grass_scales.append(1.0)
	grass_rotations.append(0.0)
	
	# UPDATE ALL INSTANCES with normal alignment
	multi_mesh.multimesh.instance_count = grass_positions.size()
	
	for i in grass_positions.size():
		var transform = Transform3D()
		
		# Align the grass to the terrain normal
		if i < grass_normals.size():
			var up = grass_normals[i]
			var right = up.cross(Vector3.FORWARD)
			if right.length_squared() < 0.01:
				right = up.cross(Vector3.RIGHT)
			right = right.normalized()
			var forward = right.cross(up).normalized()
			
			transform.basis = Basis(right, up, forward)
		
		# Apply stored rotation
		if i < grass_rotations.size():
			var normal = grass_normals[i] if i < grass_normals.size() else Vector3.UP
			transform.basis = transform.basis.rotated(normal, grass_rotations[i])
		
		# Apply stored scale
		if i < grass_scales.size():
			transform.basis = transform.basis.scaled(Vector3.ONE * grass_scales[i])
		
		# Apply position
		transform.origin = grass_positions[i]
		
		multi_mesh.multimesh.set_instance_transform(i, transform)
	
	print("Grass placed with normal alignment. Total: ", grass_positions.size())

func _clear_grass(value):
	if value and Engine.is_editor_hint():
		grass_positions.clear()
		grass_normals.clear()
		grass_scales.clear()
		grass_rotations.clear()
		if multi_mesh and multi_mesh.multimesh:
			multi_mesh.multimesh.instance_count = 0
		clear_grass = false
		print("All grass cleared!")

func _delete_last_grass(value):
	if value and Engine.is_editor_hint():
		if grass_positions.size() > 0:
			# Remove last entries from all arrays
			grass_positions.pop_back()
			if grass_normals.size() > 0:
				grass_normals.pop_back()
			if grass_scales.size() > 0:
				grass_scales.pop_back()
			if grass_rotations.size() > 0:
				grass_rotations.pop_back()
			
			# Update multimesh
			if multi_mesh and multi_mesh.multimesh:
				multi_mesh.multimesh.instance_count = grass_positions.size()
				
				# Rebuild all remaining instances
				for i in grass_positions.size():
					var transform = Transform3D()
					
					# Align the grass to the terrain normal
					if i < grass_normals.size():
						var up = grass_normals[i]
						var right = up.cross(Vector3.FORWARD)
						if right.length_squared() < 0.01:
							right = up.cross(Vector3.RIGHT)
						right = right.normalized()
						var forward = right.cross(up).normalized()
						
						transform.basis = Basis(right, up, forward)
					
					# Apply stored rotation
					if i < grass_rotations.size():
						var normal = grass_normals[i] if i < grass_normals.size() else Vector3.UP
						transform.basis = transform.basis.rotated(normal, grass_rotations[i])
					
					# Apply stored scale
					if i < grass_scales.size():
						transform.basis = transform.basis.scaled(Vector3.ONE * grass_scales[i])
					
					# Apply position
					transform.origin = grass_positions[i]
					
					multi_mesh.multimesh.set_instance_transform(i, transform)
			
			print("Last grass deleted! Remaining: ", grass_positions.size())
		else:
			print("No grass to delete!")
		
		delete_last = false

func _randomize_scales(value):
	if value and Engine.is_editor_hint() and multi_mesh and multi_mesh.multimesh:
		for i in grass_positions.size():
			var random_scale = randf_range(min_scale, max_scale)
			
			# Store the new scale
			if i < grass_scales.size():
				grass_scales[i] = random_scale
			
			var transform = Transform3D()
			
			# Align the grass to the terrain normal
			if i < grass_normals.size():
				var up = grass_normals[i]
				var right = up.cross(Vector3.FORWARD)
				if right.length_squared() < 0.01:
					right = up.cross(Vector3.RIGHT)
				right = right.normalized()
				var forward = right.cross(up).normalized()
				
				transform.basis = Basis(right, up, forward)
			
			# Apply stored rotation
			if i < grass_rotations.size():
				var normal = grass_normals[i] if i < grass_normals.size() else Vector3.UP
				transform.basis = transform.basis.rotated(normal, grass_rotations[i])
			
			# Apply the new scale
			transform.basis = transform.basis.scaled(Vector3.ONE * random_scale)
			
			# Apply position
			transform.origin = grass_positions[i]
			
			multi_mesh.multimesh.set_instance_transform(i, transform)
		
		randomize_scales_button = false
		print("Randomized scales for ", grass_positions.size(), " grass instances!")

func _randomize_rotation(value):
	if value and Engine.is_editor_hint() and multi_mesh and multi_mesh.multimesh:
		for i in grass_positions.size():
			var random_angle = deg_to_rad(randf_range(min_rotation, max_rotation))
			
			# Store the new rotation
			if i < grass_rotations.size():
				grass_rotations[i] = random_angle
			
			var transform = Transform3D()
			
			# Align the grass to the terrain normal
			if i < grass_normals.size():
				var up = grass_normals[i]
				var right = up.cross(Vector3.FORWARD)
				if right.length_squared() < 0.01:
					right = up.cross(Vector3.RIGHT)
				right = right.normalized()
				var forward = right.cross(up).normalized()
				
				transform.basis = Basis(right, up, forward)
			
			# Apply the new rotation around the normal
			transform.basis = transform.basis.rotated(grass_normals[i] if i < grass_normals.size() else Vector3.UP, random_angle)
			
			# Apply stored scale
			if i < grass_scales.size():
				transform.basis = transform.basis.scaled(Vector3.ONE * grass_scales[i])
			
			# Apply position
			transform.origin = grass_positions[i]
			
			multi_mesh.multimesh.set_instance_transform(i, transform)
		
		randomize_rotation_button = false
		print("Randomized Y-rotation for ", grass_positions.size(), " grass instances!")



#Cloud sada radi sve
"""
@tool
extends Node

@export var placement_indicator: Area3D
@export var multi_mesh: MultiMeshInstance3D
@export var painting_mode: bool = false
@export var grass_positions: Array[Vector3] = []
@export var clear_grass: bool = false : set = _clear_grass

# Scale controls
@export_range(0.1, 2.0, 0.1) var min_scale: float = 0.2
@export_range(0.1, 2.0, 0.1) var max_scale: float = 1.0
@export var randomize_scales_button: bool = false : set = _randomize_scales

# Rotation controls
@export_range(0, 360, 1) var min_rotation: float = 0.0
@export_range(0, 360, 1) var max_rotation: float = 360.0
@export var randomize_rotation_button: bool = false : set = _randomize_rotation

# Store normals for slope alignment
@export var grass_normals: Array[Vector3] = []
# Store scales for each instance
@export var grass_scales: Array[float] = []
# Store rotations for each instance
@export var grass_rotations: Array[float] = []

var escape_was_pressed: bool = false
var mouse_was_pressed: bool = false

func _ready():
	if Engine.is_editor_hint():
		print("Grass positions loaded: ", grass_positions.size())
		_update_multimesh_from_saved_positions()

func _update_multimesh_from_saved_positions():
	if multi_mesh and multi_mesh.multimesh:
		multi_mesh.multimesh.instance_count = grass_positions.size()
		for i in grass_positions.size():
			var transform = Transform3D()
			
			# Align the grass to the terrain normal
			if i < grass_normals.size():
				var up = grass_normals[i]
				var right = up.cross(Vector3.FORWARD)
				if right.length_squared() < 0.01:
					right = up.cross(Vector3.RIGHT)
				right = right.normalized()
				var forward = right.cross(up).normalized()
				
				transform.basis = Basis(right, up, forward)
			
			# Apply stored rotation
			if i < grass_rotations.size():
				var normal = grass_normals[i] if i < grass_normals.size() else Vector3.UP
				transform.basis = transform.basis.rotated(normal, grass_rotations[i])
			
			# Apply stored scale
			if i < grass_scales.size():
				transform.basis = transform.basis.scaled(Vector3.ONE * grass_scales[i])
			
			# Apply position
			transform.origin = grass_positions[i]
			
			multi_mesh.multimesh.set_instance_transform(i, transform)

func _process(delta):
	if not Engine.is_editor_hint() or not painting_mode or not placement_indicator:
		return
	
	_update_placement_from_mouse()
	
	if Input.is_key_pressed(KEY_ESCAPE):
		if not escape_was_pressed:
			painting_mode = false
			escape_was_pressed = true
	else:
		escape_was_pressed = false
	
	if Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT):
		if not mouse_was_pressed:
			_place_grass()
			mouse_was_pressed = true
	else:
		mouse_was_pressed = false

func _update_placement_from_mouse():
	var viewport = get_viewport()
	var mouse_pos = viewport.get_mouse_position()
	var camera = EditorInterface.get_editor_viewport_3d(0).get_camera_3d()
	
	if camera:
		var ray_origin = camera.project_ray_origin(mouse_pos)
		var ray_end = ray_origin + camera.project_ray_normal(mouse_pos) * 1000
		
		var space_state = camera.get_world_3d().direct_space_state
		var query = PhysicsRayQueryParameters3D.create(ray_origin, ray_end)
		var collision = space_state.intersect_ray(query)
		
		if collision:
			placement_indicator.global_position = collision.position

func _place_grass():
	if not multi_mesh or not multi_mesh.multimesh:
		return
	
	if not placement_indicator:
		return
	
	var world_pos = placement_indicator.global_position
	var local_point = multi_mesh.to_local(world_pos)
	grass_positions.append(local_point)
	
	# Get terrain normal and store it
	var viewport = get_viewport()
	var mouse_pos = viewport.get_mouse_position()
	var camera = EditorInterface.get_editor_viewport_3d(0).get_camera_3d()
	
	var terrain_normal = Vector3.UP  # Default to up
	if camera:
		var ray_origin = camera.project_ray_origin(mouse_pos)
		var ray_end = ray_origin + camera.project_ray_normal(mouse_pos) * 1000
		var space_state = camera.get_world_3d().direct_space_state
		var query = PhysicsRayQueryParameters3D.create(ray_origin, ray_end)
		var collision = space_state.intersect_ray(query)
		if collision:
			terrain_normal = collision.normal
	
	grass_normals.append(terrain_normal)
	
	# Store default scale and rotation (1.0 and 0.0)
	grass_scales.append(1.0)
	grass_rotations.append(0.0)
	
	# UPDATE ALL INSTANCES with normal alignment
	multi_mesh.multimesh.instance_count = grass_positions.size()
	
	for i in grass_positions.size():
		var transform = Transform3D()
		
		# Align the grass to the terrain normal
		if i < grass_normals.size():
			var up = grass_normals[i]
			var right = up.cross(Vector3.FORWARD)
			if right.length_squared() < 0.01:
				right = up.cross(Vector3.RIGHT)
			right = right.normalized()
			var forward = right.cross(up).normalized()
			
			transform.basis = Basis(right, up, forward)
		
		# Apply stored rotation
		if i < grass_rotations.size():
			var normal = grass_normals[i] if i < grass_normals.size() else Vector3.UP
			transform.basis = transform.basis.rotated(normal, grass_rotations[i])
		
		# Apply stored scale
		if i < grass_scales.size():
			transform.basis = transform.basis.scaled(Vector3.ONE * grass_scales[i])
		
		# Apply position
		transform.origin = grass_positions[i]
		
		multi_mesh.multimesh.set_instance_transform(i, transform)
	
	print("Grass placed with normal alignment. Total: ", grass_positions.size())

func _clear_grass(value):
	if value and Engine.is_editor_hint():
		grass_positions.clear()
		grass_normals.clear()
		grass_scales.clear()
		grass_rotations.clear()
		if multi_mesh and multi_mesh.multimesh:
			multi_mesh.multimesh.instance_count = 0
		clear_grass = false
		print("All grass cleared!")

func _randomize_scales(value):
	if value and Engine.is_editor_hint() and multi_mesh and multi_mesh.multimesh:
		for i in grass_positions.size():
			var random_scale = randf_range(min_scale, max_scale)
			
			# Store the new scale
			if i < grass_scales.size():
				grass_scales[i] = random_scale
			
			var transform = Transform3D()
			
			# Align the grass to the terrain normal
			if i < grass_normals.size():
				var up = grass_normals[i]
				var right = up.cross(Vector3.FORWARD)
				if right.length_squared() < 0.01:
					right = up.cross(Vector3.RIGHT)
				right = right.normalized()
				var forward = right.cross(up).normalized()
				
				transform.basis = Basis(right, up, forward)
			
			# Apply stored rotation
			if i < grass_rotations.size():
				var normal = grass_normals[i] if i < grass_normals.size() else Vector3.UP
				transform.basis = transform.basis.rotated(normal, grass_rotations[i])
			
			# Apply the new scale
			transform.basis = transform.basis.scaled(Vector3.ONE * random_scale)
			
			# Apply position
			transform.origin = grass_positions[i]
			
			multi_mesh.multimesh.set_instance_transform(i, transform)
		
		randomize_scales_button = false
		print("Randomized scales for ", grass_positions.size(), " grass instances!")

func _randomize_rotation(value):
	if value and Engine.is_editor_hint() and multi_mesh and multi_mesh.multimesh:
		for i in grass_positions.size():
			var random_angle = deg_to_rad(randf_range(min_rotation, max_rotation))
			
			# Store the new rotation
			if i < grass_rotations.size():
				grass_rotations[i] = random_angle
			
			var transform = Transform3D()
			
			# Align the grass to the terrain normal
			if i < grass_normals.size():
				var up = grass_normals[i]
				var right = up.cross(Vector3.FORWARD)
				if right.length_squared() < 0.01:
					right = up.cross(Vector3.RIGHT)
				right = right.normalized()
				var forward = right.cross(up).normalized()
				
				transform.basis = Basis(right, up, forward)
			
			# Apply the new rotation around the normal
			transform.basis = transform.basis.rotated(grass_normals[i] if i < grass_normals.size() else Vector3.UP, random_angle)
			
			# Apply stored scale
			if i < grass_scales.size():
				transform.basis = transform.basis.scaled(Vector3.ONE * grass_scales[i])
			
			# Apply position
			transform.origin = grass_positions[i]
			
			multi_mesh.multimesh.set_instance_transform(i, transform)
		
		randomize_rotation_button = false
		print("Randomized Y-rotation for ", grass_positions.size(), " grass instances!")
"""
