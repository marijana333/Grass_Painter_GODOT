@tool
extends Node

@export var multi_mesh: MultiMeshInstance3D
@export var instance_mesh: Mesh
@export var target_mesh_instance: MeshInstance3D
@export var instance_count: int = 100
@export var spawn_range: float = 100.0

# Scale and rotation settings
@export_range(0.1, 2.0, 0.1) var min_scale: float = 0.2
@export_range(0.1, 2.0, 0.1) var max_scale: float = 1.0
@export var random_rotation: bool = true

@export var generate_multimesh: bool = false : set = _set_generate_multimesh
@export var clear_multimesh: bool = false : set = _set_clear_multimesh

func _set_generate_multimesh(value: bool):
	generate_multimesh = value
	if generate_multimesh:
		if Engine.is_editor_hint():
			call_deferred("_generate_limited_multimesh_deferred")
		else:
			_generate_limited_multimesh()
		generate_multimesh = false

func _set_clear_multimesh(value: bool):
	clear_multimesh = value
	if clear_multimesh:
		if Engine.is_editor_hint():
			call_deferred("_clear_multimesh_deferred")
		else:
			_clear_multimesh()
		clear_multimesh = false

func _generate_limited_multimesh_deferred():
	_generate_limited_multimesh()

func _clear_multimesh_deferred():
	_clear_multimesh()

func _clear_multimesh():
	if not is_instance_valid(multi_mesh):
		return
	
	if multi_mesh.multimesh:
		multi_mesh.multimesh = null
	
	if Engine.is_editor_hint():
		notify_property_list_changed()
	
	print("MultiMesh cleared")

func _generate_limited_multimesh():
	# 1. Validate
	if not is_instance_valid(multi_mesh) or not is_instance_valid(target_mesh_instance):
		push_error("MultiMeshInstance3D or Target MeshInstance3D is not valid.")
		return
	
	if not instance_mesh:
		push_error("Instance Mesh must be assigned.")
		return
	
	# 2. Get target mesh
	var target_mesh = target_mesh_instance.mesh
	if not target_mesh:
		push_error("Target MeshInstance3D has no mesh assigned.")
		return
	
	# 3. Get mesh data with MeshDataTool
	var mdt = MeshDataTool.new()
	var array_mesh = target_mesh
	if not array_mesh is ArrayMesh:
		array_mesh = ArrayMesh.new()
		array_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, target_mesh.get_mesh_arrays())
	
	if mdt.create_from_surface(array_mesh, 0) != OK:
		push_error("Failed to create MeshDataTool from target mesh.")
		return
	
	# 4. Collect spawn positions AND normals
	var potential_positions = []
	var potential_normals = []
	
	for face_index in range(mdt.get_face_count()):
		# Get vertices of this triangle
		var vertex_indices = [mdt.get_face_vertex(face_index, 0),
							mdt.get_face_vertex(face_index, 1),
							mdt.get_face_vertex(face_index, 2)]
		
		var vertices = []
		var normals = []
		for i in range(3):
			var vertex = mdt.get_vertex(vertex_indices[i])
			var normal = mdt.get_vertex_normal(vertex_indices[i])
			# Transform to world space
			var world_vertex = target_mesh_instance.global_transform * vertex
			var world_normal = (target_mesh_instance.global_transform.basis * normal).normalized()
			vertices.append(world_vertex)
			normals.append(world_normal)
		
		# Get barycentric coordinates for random point on triangle
		var random_weights = _get_random_barycentric_coords()
		
		# Interpolate position
		var spawn_position = (vertices[0] * random_weights.x + 
							vertices[1] * random_weights.y + 
							vertices[2] * random_weights.z)
		
		# Interpolate normal
		var spawn_normal = (normals[0] * random_weights.x + 
						   normals[1] * random_weights.y + 
						   normals[2] * random_weights.z).normalized()
		
		potential_positions.append(spawn_position)
		potential_normals.append(spawn_normal)
	
	# 5. Filter by spawn range
	var filtered_positions = []
	var filtered_normals = []
	var multimesh_origin = multi_mesh.global_transform.origin
	
	for i in range(potential_positions.size()):
		var world_pos = potential_positions[i]
		var distance = multimesh_origin.distance_to(world_pos)
		
		if distance <= spawn_range:
			filtered_positions.append(world_pos)
			filtered_normals.append(potential_normals[i])
	
	# 6. Limit to instance count
	if filtered_positions.size() > instance_count:
		# Create indices array for shuffling
		var indices = range(filtered_positions.size())
		indices.shuffle()
		indices = indices.slice(0, instance_count)
		
		var temp_positions = []
		var temp_normals = []
		for idx in indices:
			temp_positions.append(filtered_positions[idx])
			temp_normals.append(filtered_normals[idx])
		
		filtered_positions = temp_positions
		filtered_normals = temp_normals
	
	# 7. Create transforms with proper alignment and rotation
	var transforms = []
	
	for i in range(filtered_positions.size()):
		var world_pos = filtered_positions[i]
		var normal = filtered_normals[i]
		var local_pos = multi_mesh.to_local(world_pos)
		
		# Create transform aligned to surface normal (like grass plugin)
		var transform = Transform3D()
		
		# Build basis aligned to normal
		var up = normal
		var right = up.cross(Vector3.FORWARD)
		if right.length_squared() < 0.01:
			right = up.cross(Vector3.RIGHT)
		right = right.normalized()
		var forward = right.cross(up).normalized()
		
		transform.basis = Basis(right, up, forward)
		
		# Apply random rotation around the normal (Y rotation in local space)
		if random_rotation:
			var random_angle = randf_range(0, 360)
			transform.basis = transform.basis.rotated(up, deg_to_rad(random_angle))
		
		# Apply random scale
		var random_scale = randf_range(min_scale, max_scale)
		transform.basis = transform.basis.scaled(Vector3.ONE * random_scale)
		
		# Set position
		transform.origin = local_pos
		
		transforms.append(transform)
	
	# 8. Setup MultiMesh
	multi_mesh.multimesh = MultiMesh.new()
	multi_mesh.multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multi_mesh.multimesh.mesh = instance_mesh
	multi_mesh.multimesh.instance_count = transforms.size()
	
	for i in range(transforms.size()):
		multi_mesh.multimesh.set_instance_transform(i, transforms[i])
	
	if Engine.is_editor_hint():
		notify_property_list_changed()
	
	print("MultiMesh generated with ", transforms.size(), " instances")

func _get_random_barycentric_coords() -> Vector3:
	var r1 = randf()
	var r2 = randf()
	
	if r1 + r2 > 1.0:
		r1 = 1.0 - r1
		r2 = 1.0 - r2
	
	return Vector3(r1, r2, 1.0 - r1 - r2)
	
