class_name NetReader
extends RefCounted
## Bounds-checked little-endian reader over a received packet. Never errors:
## reading past the end sets ok = false and returns zero, so decoders check ok
## (and at_end()) once at the end. Non-finite floats also clear ok.

var ok: bool = true
var _bytes: PackedByteArray
var _cursor: int = 0


func _init(bytes: PackedByteArray, start: int = 0) -> void:
	_bytes = bytes
	_cursor = start


func at_end() -> bool:
	return _cursor == _bytes.size()


func _take(count: int) -> int:
	if not ok or _cursor + count > _bytes.size():
		ok = false
		return -1
	var at: int = _cursor
	_cursor += count
	return at


func u8() -> int:
	var at: int = _take(1)
	return _bytes.decode_u8(at) if at >= 0 else 0


func s8() -> int:
	var at: int = _take(1)
	return _bytes.decode_s8(at) if at >= 0 else 0


func u16() -> int:
	var at: int = _take(2)
	return _bytes.decode_u16(at) if at >= 0 else 0


func s16() -> int:
	var at: int = _take(2)
	return _bytes.decode_s16(at) if at >= 0 else 0


func u32() -> int:
	var at: int = _take(4)
	return _bytes.decode_u32(at) if at >= 0 else 0


func s32() -> int:
	var at: int = _take(4)
	return _bytes.decode_s32(at) if at >= 0 else 0


func f32() -> float:
	var at: int = _take(4)
	return _finite(_bytes.decode_float(at)) if at >= 0 else 0.0


func f64() -> float:
	var at: int = _take(8)
	return _finite(_bytes.decode_double(at)) if at >= 0 else 0.0


func vec3() -> Vector3:
	return Vector3(f32(), f32(), f32())


## Printable-ASCII text of `length` bytes (anything else clears ok).
func ascii(length: int) -> String:
	var at: int = _take(length)
	if at < 0:
		return ""
	var part: PackedByteArray = _bytes.slice(at, at + length)
	for byte: int in part:
		if byte < 32 or byte > 126:
			ok = false
			return ""
	return part.get_string_from_ascii()


func _finite(value: float) -> float:
	if is_finite(value):
		return value
	ok = false
	return 0.0
