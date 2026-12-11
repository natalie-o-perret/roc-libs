## Typed requests become packets, without transport or filesystem effects.
import RequestTypes
import RequestLimits
import AttrTypes
import AttrEncode
import Fields
import Wire

RequestEncode :: [].{
	write : RequestTypes.Info -> Try(Wire.Packet, RequestTypes.EncodeErr)
	write = |info| {
		_ = RequestLimits.check(info.body)?
		start = Fields.bytes32(info.id)
		(kind, payload) = match info.body {
			Open(value) => {
				with_path = Fields.append_string(start, value.path)?
				attrs = AttrEncode.write(value.attrs)?
				bytes = Fields.append_bytes(with_path.concat(Fields.bytes32(value.flags)), attrs)?
				(3, bytes)
			}
			Close(value) => (4, Fields.append_string(start, value)?)
			Read(value) => {
				with_handle = Fields.append_string(start, value.handle)?
				(5, with_handle.concat(Fields.bytes64(value.offset)).concat(Fields.bytes32(value.length)))
			}
			Write(value) => {
				with_handle = Fields.append_string(start, value.handle)?
				(6, Fields.append_string(with_handle.concat(Fields.bytes64(value.offset)), value.data)?)
			}
			Lstat(value) => (7, Fields.append_string(start, value)?)
			Fstat(value) => (8, Fields.append_string(start, value)?)
			Setstat(value) => (9, attributes(start, value.path, value.attrs)?)
			Fsetstat(value) => (10, attributes(start, value.handle, value.attrs)?)
			Opendir(value) => (11, Fields.append_string(start, value)?)
			Readdir(value) => (12, Fields.append_string(start, value)?)
			Remove(value) => (13, Fields.append_string(start, value)?)
			Mkdir(value) => (14, attributes(start, value.path, value.attrs)?)
			Rmdir(value) => (15, Fields.append_string(start, value)?)
			Realpath(value) => (16, Fields.append_string(start, value)?)
			Stat(value) => (17, Fields.append_string(start, value)?)
			Rename(value) => {
				with_old = Fields.append_string(start, value.oldpath)?
				(18, Fields.append_string(with_old, value.newpath)?)
			}
			Readlink(value) => (19, Fields.append_string(start, value)?)
			Extended(value) => {
				with_name = Fields.append_string(start, value.name)?
				(200, Fields.append_bytes(with_name, value.data)?)
			}
		}
		Ok({ kind, payload })
	}
}

attributes : List(U8), List(U8), AttrTypes.Info -> Try(List(U8), [TooLarge])
attributes = |out, name, info| {
	with_name = Fields.append_string(out, name)?
	bytes = AttrEncode.write(info)?
	Fields.append_bytes(with_name, bytes)
}
