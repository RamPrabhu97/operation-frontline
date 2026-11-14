@tool
class_name LevelBlock
extends StaticBody3D
## A primitive box for blockout levels: one BoxMesh plus a matching BoxShape3D,
## centred on the node origin. Built at load time (also in the editor, so levels
## are visible while editing). Generated children are not saved into the scene.
## Static box collision only (no trimesh), per the performance rules.

@export var size: Vector3 = Vector3.ONE:
	set(value):
		size = value
		_rebuild()
@export var material: Material:
	set(value):
		material = value
		_rebuild()
## Off for purely visual geometry (e.g. stair steps that use a ramp collider).
@export var has_collision: bool = true:
	set(value):
		has_collision = value
		_rebuild()
## Off for invisible colliders (e.g. the ramp collider over stairs).
@export var has_mesh: bool = true:
	set(value):
		has_mesh = value
		_rebuild()

var _mesh_instance: MeshInstance3D
var _collision_shape: CollisionShape3D


func _ready() -> void:
	set_process(false)
	set_physics_process(false)
	_rebuild()


func _rebuild() -> void:
	if not is_inside_tree():
		return
	if _mesh_instance != null:
		_mesh_instance.queue_free()
		_mesh_instance = null
	if _collision_shape != null:
		_collision_shape.queue_free()
		_collision_shape = null

	if has_mesh:
		var mesh: BoxMesh = BoxMesh.new()
		mesh.size = size
		_mesh_instance = MeshInstance3D.new()
		_mesh_instance.mesh = mesh
		_mesh_instance.material_override = material
		_mesh_instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(_mesh_instance, false, Node.INTERNAL_MODE_FRONT)
	if has_collision:
		var shape: BoxShape3D = BoxShape3D.new()
		shape.size = size
		_collision_shape = CollisionShape3D.new()
		_collision_shape.shape = shape
		add_child(_collision_shape, false, Node.INTERNAL_MODE_FRONT)


## Swaps the visible material without rebuilding (no allocation). Presentation only.
func set_surface_material(surface_material: Material) -> void:
	if _mesh_instance != null:
		_mesh_instance.material_override = surface_material
