## SFTP v3 has one flag for the atime/mtime pair, in that order.
import AttrTypes
import Fields
import Pairs

AttrDecode :: [].{
	read : List(U8) -> Try((AttrTypes.Info, List(U8)), [Incomplete, UnsupportedFlags(U32)])
	read = |bytes| {
		(flags, rest) = Fields.u32(bytes)?
		_ = (if (flags.bitwise_and(0x7FFFFFF0) == 0) Ok({}) else Err(UnsupportedFlags(flags)))?
		(size, after_size) = optional(flags, 1, rest, Fields.u64)?
		(owner, after_owner) = optional(flags, 2, after_size, read_owner)?
		(permissions, after_mode) = optional(flags, 4, after_owner, Fields.u32)?
		(times, after_times) = optional(flags, 8, after_mode, read_times)?
		(extended, after_extended) = optional(flags, 0x80000000, after_times, read_extended)?
		Ok(({ size, owner, permissions, times, extended }, after_extended))
	}
}

optional : U32, U32, List(U8), (List(U8) -> Try((a, List(U8)), [Incomplete])) -> Try(([Absent, Present(a)], List(U8)), [Incomplete])
optional = |flags, bit, bytes, decode_value|
	if (flags.bitwise_and(bit) == 0) Ok((Absent, bytes)) else decode_value(bytes).map_ok(|(value, rest)| (Present(value), rest))

read_owner : List(U8) -> Try(({ uid : U32, gid : U32 }, List(U8)), [Incomplete])
read_owner = |bytes| {
	(uid, after_uid) = Fields.u32(bytes)?
	(gid, rest) = Fields.u32(after_uid)?
	Ok(({ uid, gid }, rest))
}

read_times : List(U8) -> Try(({ atime : U32, mtime : U32 }, List(U8)), [Incomplete])
read_times = |bytes| {
	(atime, after_atime) = Fields.u32(bytes)?
	(mtime, rest) = Fields.u32(after_atime)?
	Ok(({ atime, mtime }, rest))
}

read_extended : List(U8) -> Try((List(Pairs.Pair), List(U8)), [Incomplete])
read_extended = |bytes| {
	(count, rest) = Fields.u32(bytes)?
	Pairs.read_count(rest, count)
}
