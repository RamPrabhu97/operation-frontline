class_name NetWriter
extends RefCounted
## Little-endian writer for outgoing messages (StreamPeerBuffer underneath).
## The first byte is the message id (or, for a reusable message part, its own
## leading byte such as a record count).

var _buffer: StreamPeerBuffer = StreamPeerBuffer.new()


func _init(first_byte: int) -> void:
	_buffer.big_endian = false
	_buffer.put_u8(first_byte)


func u8(value: int) -> NetWriter:
	_buffer.put_u8(value)
	return self


func s8(value: int) -> NetWriter:
	_buffer.put_8(value)
	return self


func u16(value: int) -> NetWriter:
	_buffer.put_u16(value)
	return self


func s16(value: int) -> NetWriter:
	_buffer.put_16(value)
	return self


func u32(value: int) -> NetWriter:
	_buffer.put_u32(value)
	return self


func s32(value: int) -> NetWriter:
	_buffer.put_32(value)
	return self


func f32(value: float) -> NetWriter:
	_buffer.put_float(value)
	return self


func f64(value: float) -> NetWriter:
	_buffer.put_double(value)
	return self


func vec3(value: Vector3) -> NetWriter:
	return f32(value.x).f32(value.y).f32(value.z)


## Length-prefixed printable ASCII, truncated to max_bytes; other characters become '?'.
func ascii(text: String, max_bytes: int) -> NetWriter:
	var bytes: PackedByteArray = []
	for i: int in mini(text.length(), max_bytes):
		var code: int = text.unicode_at(i)
		bytes.append(code if code >= 32 and code <= 126 else 63)
	_buffer.put_u8(bytes.size())
	_buffer.put_data(bytes)
	return self


func bytes() -> PackedByteArray:
	return _buffer.data_array
