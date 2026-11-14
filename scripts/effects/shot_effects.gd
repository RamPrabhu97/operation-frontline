class_name ShotEffects
extends Node3D
## Client-only shot presentation: pooled tracers (weapon tip -> end point) and impact
## markers (hit point, facing the surface normal). All meshes are created once in
## _ready and recycled oldest-first; nothing is created or freed per shot.
## Processes only while an effect is visible. Never decides anything: it only
## draws ShotResults it is given.

@export var config: ShotEffectsConfig
@export var tracer_material: Material
@export var impact_material: Material

var _tracers: Array[MeshInstance3D] = []
var _impacts: Array[MeshInstance3D] = []
var _tracer_time: Array[float] = []
var _impact_time: Array[float] = []
var _next_tracer: int = 0
var _next_impact: int = 0
var _visible_count: int = 0


func _ready() -> void:
	set_process(false)
	set_physics_process(false)
	# Effects are placed from the physics step; interpolating would smear them
	# from their previous (recycled) position.
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	if config == null:
		push_error("ShotEffects: config is not assigned.")
		return
	var tracer_mesh: BoxMesh = BoxMesh.new()
	tracer_mesh.size = Vector3(config.tracer_width, config.tracer_width, 1.0)
	var impact_mesh: BoxMesh = BoxMesh.new()
	impact_mesh.size = Vector3(config.impact_size, config.impact_size, 0.005)
	_tracer_time.resize(config.tracer_pool_size)
	_tracer_time.fill(0.0)
	_impact_time.resize(config.impact_pool_size)
	_impact_time.fill(0.0)
	for i: int in config.tracer_pool_size:
		_tracers.append(_make_instance(tracer_mesh, tracer_material, "Tracer%d" % i))
	for i: int in config.impact_pool_size:
		_impacts.append(_make_instance(impact_mesh, impact_material, "Impact%d" % i))


## Draws one resolved shot. Rejected shots draw nothing. tracer_start is where the
## tracer is drawn from (the weapon placeholder's tip); it is presentation only.
## The shot itself started at result.start_position (the real muzzle).
func show_shot(result: ShotResult, tracer_start: Vector3) -> void:
	if config == null or not result.accepted:
		return
	var span: Vector3 = result.end_position - tracer_start
	var length: float = span.length()
	if length > 0.001:
		var tracer: MeshInstance3D = _tracers[_next_tracer]
		var basis: Basis = _facing_basis(span / length).scaled_local(Vector3(1.0, 1.0, length))
		tracer.global_transform = Transform3D(basis, tracer_start + span * 0.5)
		_activate(tracer, _tracer_time, _next_tracer, config.tracer_duration)
		_next_tracer = (_next_tracer + 1) % _tracers.size()
	if result.is_hit and not result.normal.is_zero_approx():
		var impact: MeshInstance3D = _impacts[_next_impact]
		impact.global_transform = Transform3D(_facing_basis(result.normal),
				result.end_position + result.normal * config.impact_surface_offset)
		_activate(impact, _impact_time, _next_impact, config.impact_duration)
		_next_impact = (_next_impact + 1) % _impacts.size()


func get_tracers() -> Array[MeshInstance3D]:
	return _tracers


func get_impacts() -> Array[MeshInstance3D]:
	return _impacts


func _process(delta: float) -> void:
	advance(delta)


## Ages every visible effect by `delta` seconds and hides expired ones. Called by
## _process; tests call it directly with a fixed step (processing disabled) so
## effect timing never depends on real frame times.
func advance(delta: float) -> void:
	_tick_pool(_tracers, _tracer_time, delta)
	_tick_pool(_impacts, _impact_time, delta)
	if _visible_count <= 0:
		_visible_count = 0
		set_process(false)


func _activate(instance: MeshInstance3D, times: Array[float], index: int, duration: float) -> void:
	if not instance.visible:
		instance.visible = true
		_visible_count += 1
	times[index] = duration
	set_process(true)


func _tick_pool(pool: Array[MeshInstance3D], times: Array[float], delta: float) -> void:
	for i: int in pool.size():
		if not pool[i].visible:
			continue
		times[i] -= delta
		if times[i] <= 0.0:
			pool[i].visible = false
			_visible_count -= 1


func _make_instance(mesh: Mesh, material: Material, instance_name: String) -> MeshInstance3D:
	var instance: MeshInstance3D = MeshInstance3D.new()
	instance.name = instance_name
	instance.mesh = mesh
	instance.material_override = material
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	instance.visible = false
	add_child(instance)
	return instance


## Basis whose -Z points along `direction` (unit), with a safe up vector.
static func _facing_basis(direction: Vector3) -> Basis:
	var up: Vector3 = Vector3.RIGHT if absf(direction.y) > 0.99 else Vector3.UP
	return Basis.looking_at(direction, up)
