class_name WeaponVisual
extends MeshInstance3D
## Placeholder weapon mesh under the player's visual pivot (so it follows the
## crouch scale). One box mesh per slot is built once; the box's front end sits
## at the definition's muzzle offset plus its visual_offset/visual_rotation
## (so it shows outside the capsule). Hidden while switching. Purely visual:
## never used as a ray origin and never decides anything; shots keep using
## WeaponDefinition.muzzle_offset.

var _inventory: WeaponInventory
var _meshes: Array[BoxMesh] = []


## Builds the per-slot meshes and shows the current weapon.
func setup(inventory: WeaponInventory) -> void:
	_inventory = inventory
	_meshes.clear()
	for definition: WeaponDefinition in inventory.slots:
		var box: BoxMesh = BoxMesh.new()
		box.size = Vector3(definition.visual_width, definition.visual_width, definition.visual_length)
		_meshes.append(box)
	_show_slot(inventory.current_slot)


## Shows the inventory's current slot again (after a respawn reset).
func refresh() -> void:
	_show_slot(_inventory.current_slot)


func on_weapon_event(event: WeaponEvent) -> void:
	if event.type == WeaponEvent.Type.SWITCH_STARTED:
		visible = false
	elif event.type == WeaponEvent.Type.SWITCH_FINISHED:
		_show_slot(event.slot)


func _show_slot(slot: int) -> void:
	if not _inventory.has_slot(slot):
		visible = false
		return
	var definition: WeaponDefinition = _inventory.slots[slot]
	mesh = _meshes[slot]
	# -Z is forward: centre the box half its length behind the muzzle, then apply
	# the visual-only offset and rotation.
	position = definition.muzzle_offset + Vector3(0.0, 0.0, definition.visual_length * 0.5) \
			+ definition.visual_offset
	rotation_degrees = definition.visual_rotation_degrees
	visible = true


## World position of the box's front end (tests compare it with the shot muzzle).
func get_front_position() -> Vector3:
	return global_transform * Vector3(0.0, 0.0, -(mesh as BoxMesh).size.z * 0.5)


## Where tracers are drawn from: the box's front end, or the shot's own start
## while the weapon is hidden (switching) or has no mesh.
func tracer_start(result: ShotResult) -> Vector3:
	if not visible or mesh == null:
		return result.start_position
	return get_front_position()


## Hooks the owner's weapon events (hide/show on switch) and respawn (refresh).
func follow(weapon_events: Signal, respawned: Signal) -> void:
	weapon_events.connect(on_weapon_event)
	respawned.connect(refresh)
