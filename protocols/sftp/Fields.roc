## SFTP's big-endian integers and binary, length-prefixed strings.
Fields :: [].{
	max_packet_size : U64
	max_packet_size = 16_777_216

	check_handle : List(U8) -> Try({}, [HandleTooLong(U64)])
	check_handle = |value| if (value.len() > 256) Err(HandleTooLong(value.len())) else Ok({})

	u32 : List(U8) -> Try((U32, List(U8)), [Incomplete])
	u32 = |bytes| word(bytes, 4).map_ok(|(value, rest)| (value.to_u32_wrap(), rest))

	u64 : List(U8) -> Try((U64, List(U8)), [Incomplete])
	u64 = |bytes| word(bytes, 8)

	string : List(U8) -> Try((List(U8), List(U8)), [Incomplete])
	string = |bytes| {
		(length, rest) = u32(bytes)?
		count = length.to_u64()
		if (rest.len() < count) Err(Incomplete) else Ok((rest.take_first(count), rest.drop_first(count)))
	}

	bytes32 : U32 -> List(U8)
	bytes32 = |value| [24, 16, 8, 0].map(|shift| value.shr_zf_wrap(shift).to_u8_wrap())

	bytes64 : U64 -> List(U8)
	bytes64 = |value| [56, 48, 40, 32, 24, 16, 8, 0].map(|shift| value.shr_zf_wrap(shift).to_u8_wrap())

	append_bytes : List(U8), List(U8) -> Try(List(U8), [TooLarge])
	append_bytes = |out, value| match out.len() <= max_packet_size {
		False => Err(TooLarge)
		True => if (value.len() > max_packet_size - out.len()) Err(TooLarge) else Ok(out.concat(value))
	}

	## Bound intermediate buffers, not just the final frame.
	append_string : List(U8), List(U8) -> Try(List(U8), [TooLarge])
	append_string = |out, value| {
		match out.len() <= max_packet_size - 4 {
			False => Err(TooLarge)
			True => if (value.len() > max_packet_size - 4 - out.len())
				Err(TooLarge)
			else
				Ok(out.concat(bytes32(value.len().to_u32_wrap())).concat(value))
		}
	}
}

word : List(U8), U64 -> Try((U64, List(U8)), [Incomplete])
word = |bytes, count|
	if (bytes.len() < count)
		Err(Incomplete)
	else
		Ok((bytes.take_first(count).fold(0, |value, byte| value.shl_wrap(8).bitwise_or(byte.to_u64())), bytes.drop_first(count)))

expect Fields.u32([0xDE, 0xAD, 0xBE, 0xEF, 1]) == Ok((0xDEADBEEF, [1]))
expect Fields.u64([1, 2, 3, 4, 5, 6, 7, 8, 9]) == Ok((0x0102030405060708, [9]))
expect Fields.u64(Fields.bytes64(0xFFFFFFFFFFFFFFFF)) == Ok((0xFFFFFFFFFFFFFFFF, []))
expect Fields.u32(Fields.bytes32(0xFFFFFFFF)) == Ok((0xFFFFFFFF, []))
expect Fields.u32([0, 0, 0]) == Err(Incomplete)
expect Fields.u64(List.repeat(0, 7)) == Err(Incomplete)
expect Fields.string([0, 0, 0, 3, 0, 0xFF, 1, 9]) == Ok(([0, 0xFF, 1], [9]))
expect Fields.string([0, 0, 0, 0, 9]) == Ok(([], [9]))
expect Fields.string([0xFF, 0xFF, 0xFF, 0xFF]) == Err(Incomplete)
expect Fields.append_string([9], [0, 0xFF]) == Ok([9, 0, 0, 0, 2, 0, 0xFF])
expect Fields.append_bytes([1], [2, 3]) == Ok([1, 2, 3])
expect Fields.check_handle(List.repeat(0, 256)) == Ok({})
expect Fields.check_handle(List.repeat(0, 257)) == Err(HandleTooLong(257))
