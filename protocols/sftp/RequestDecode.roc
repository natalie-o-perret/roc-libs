## Request payloads after the id, using the v3 packet numbers.
import RequestTypes
import AttrTypes
import AttrDecode
import Fields

RequestDecode :: [].{
	read : U8, List(U8) -> Try((RequestTypes.Body, List(U8)), [Incomplete, UnsupportedFlags(U32), UnsupportedPacket(U8)])
	read = |kind, bytes| match kind {
		3 => {
			(path, after_path) = Fields.string(bytes)?
			(flags, after_flags) = Fields.u32(after_path)?
			(attrs, rest) = AttrDecode.read(after_flags)?
			Ok((Open({ path, flags, attrs }), rest))
		}
		4 => Fields.string(bytes).map_ok(|(value, rest)| (Close(value), rest))
		5 => {
			(handle, after_handle) = Fields.string(bytes)?
			(offset, after_offset) = Fields.u64(after_handle)?
			(length, rest) = Fields.u32(after_offset)?
			Ok((Read({ handle, offset, length }), rest))
		}
		6 => {
			(handle, after_handle) = Fields.string(bytes)?
			(offset, after_offset) = Fields.u64(after_handle)?
			(data, rest) = Fields.string(after_offset)?
			Ok((Write({ handle, offset, data }), rest))
		}
		7 => Fields.string(bytes).map_ok(|(value, rest)| (Lstat(value), rest))
		8 => Fields.string(bytes).map_ok(|(value, rest)| (Fstat(value), rest))
		9 => attributes(bytes).map_ok(|(path, attrs, rest)| (Setstat({ path, attrs }), rest))
		10 => attributes(bytes).map_ok(|(handle, attrs, rest)| (Fsetstat({ handle, attrs }), rest))
		11 => Fields.string(bytes).map_ok(|(value, rest)| (Opendir(value), rest))
		12 => Fields.string(bytes).map_ok(|(value, rest)| (Readdir(value), rest))
		13 => Fields.string(bytes).map_ok(|(value, rest)| (Remove(value), rest))
		14 => attributes(bytes).map_ok(|(path, attrs, rest)| (Mkdir({ path, attrs }), rest))
		15 => Fields.string(bytes).map_ok(|(value, rest)| (Rmdir(value), rest))
		16 => Fields.string(bytes).map_ok(|(value, rest)| (Realpath(value), rest))
		17 => Fields.string(bytes).map_ok(|(value, rest)| (Stat(value), rest))
		18 => {
			(oldpath, after_old) = Fields.string(bytes)?
			(newpath, rest) = Fields.string(after_old)?
			Ok((Rename({ oldpath, newpath }), rest))
		}
		19 => Fields.string(bytes).map_ok(|(value, rest)| (Readlink(value), rest))
		200 => Fields.string(bytes).map_ok(|(name, data)| (Extended({ name, data }), []))
		_ => Err(UnsupportedPacket(kind))
	}
}

attributes : List(U8) -> Try((List(U8), AttrTypes.Info, List(U8)), [Incomplete, UnsupportedFlags(U32)])
attributes = |bytes| {
	(name, after_name) = Fields.string(bytes)?
	(attrs, rest) = AttrDecode.read(after_name)?
	Ok((name, attrs, rest))
}
