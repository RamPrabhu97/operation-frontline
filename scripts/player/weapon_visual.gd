class_name WeaponVisual
extends MeshInstance3D
## Placeholder weapon mesh under the player's visual pivot (so it follows the
## crouch scale). One box mesh per slot is built once; the box's front end sits
## at the definition's muzzle offset. Hidden while switching. Purely visual:
## never used as a ray origin and never decides anything.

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
	# -Z is forward: centre the box half its length behind the muzzle.
	position = definition.muzzle_offset + Vector3(0.0, 0.0, definition.visual_length * 0.5)
	visible = true
