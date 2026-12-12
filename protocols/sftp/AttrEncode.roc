## Only present fields are sent, with the exact v3 flag layout.
import AttrTypes
import Fields
import Pairs

AttrEncode :: [].{
	write : AttrTypes.Info -> Try(List(U8), [TooLarge])
	write = |info| {
		flags = bit(info.size, 1)
			.bitwise_or(bit(info.owner, 2))
			.bitwise_or(bit(info.permissions, 4))
			.bitwise_or(bit(info.times, 8))
			.bitwise_or(bit(info.extended, 0x80000000))
		size = match info.size {
			Absent => []
			Present(value) => Fields.bytes64(value)
		}
		owner = match info.owner {
			Absent => []
			Present(value) => Fields.bytes32(value.uid).concat(Fields.bytes32(value.gid))
		}
		mode = match info.permissions {
			Absent => []
			Present(value) => Fields.bytes32(value)
		}
		times = match info.times {
			Absent => []
			Present(value) => Fields.bytes32(value.atime).concat(Fields.bytes32(value.mtime))
		}
		out = Fields.bytes32(flags)
			.concat(size)
			.concat(owner)
			.concat(mode)
			.concat(times)
		match info.extended {
			Absent => Ok(out)
			Present(pairs) => {
				if pairs.len() > Fields.max_packet_size // 8 {
					return Err(TooLarge)
				}
				Pairs.write(out.concat(Fields.bytes32(pairs.len().to_u32_wrap())), pairs)
			}
		}
	}
}

bit : [Absent, Present(a)], U32 -> U32
bit = |value, flag| match value {
	Absent => 0
	Present(_) => flag
}
