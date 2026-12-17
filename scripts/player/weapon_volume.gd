class_name WeaponVolume
extends RefCounted
## A coarse solid model of a weapon, used to keep the hands on its surface:
## a 5 mm grid in the weapon pivot's space where each solid cell stores how
## deep it is (in cells) below the nearest empty cell. Baked offline by
## tools/bake_weapon_volumes.py (see there for what counts as solid).

var cell := 0.005
var origin := Vector3.ZERO
var dims := Vector3i.ZERO
var depth := PackedByteArray()


## Loads a volume baked by tools/bake_weapon_volumes.py.
static func load_baked(path: String) -> WeaponVolume:
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		push_warning("No weapon volume at %s; hands won't be kept off the weapon." % path)
		return null
	var vol := WeaponVolume.new()
	vol.origin = Vector3(f.get_float(), f.get_float(), f.get_float())
	vol.dims = Vector3i(f.get_32(), f.get_32(), f.get_32())
	vol.cell = f.get_float()
	vol.depth = f.get_buffer(vol.dims.x * vol.dims.y * vol.dims.z)
	return vol


## How far `p` (weapon space) is inside the weapon, in metres; 0 if outside.
func depth_at(p: Vector3) -> float:
	var idx := _index(p)
	return 0.0 if idx < 0 else depth[idx] * cell


## Direction out of the weapon at `p` (weapon space): down the depth
## gradient, or sideways when the point sits mid-way through a thin plate
## (where the gradient cancels out).
func outward(p: Vector3) -> Vector3:
	for k in [1.0, 2.0]:
		var e: float = cell * k
		var g := Vector3(
			depth_at(p - Vector3(e, 0, 0)) - depth_at(p + Vector3(e, 0, 0)),
			depth_at(p - Vector3(0, e, 0)) - depth_at(p + Vector3(0, e, 0)),
			depth_at(p - Vector3(0, 0, e)) - depth_at(p + Vector3(0, 0, e)))
		if g.length() > 0.0:
			return g.normalized()
	return Vector3(1.0 if p.x >= 0.0 else -1.0, 0.0, 0.0)


func _index(p: Vector3) -> int:
	var q := (p - origin) / cell
	var x := floori(q.x)
	var y := floori(q.y)
	var z := floori(q.z)
	if x < 0 or y < 0 or z < 0 or x >= dims.x or y >= dims.y or z >= dims.z:
		return -1
	return _i(x, y, z)


func _i(x: int, y: int, z: int) -> int:
	return x + y * dims.x + z * dims.x * dims.y
