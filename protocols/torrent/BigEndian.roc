## Big-endian U32s, the byte order of the BitTorrent wire and of SHA-1.
BigEndian :: [].{

	## The U32 in the 4 bytes at `pos`, or `OutOfBounds` when they aren't all there.
	u32_at : List(U8), U64 -> Try(U32, [OutOfBounds])
	u32_at = |bytes, pos| {
		word = bytes.sublist({ start: pos, len: 4 })
		match word.len() {
			4 => Ok(word.fold(0, |acc, byte| acc.shl_wrap(8).bitwise_or(byte.to_u32())))
			_ => Err(OutOfBounds)
		}
	}

	u32_bytes : U32 -> List(U8)
	u32_bytes = |word| [24, 16, 8, 0].map(|shift| word.shr_zf_wrap(shift).to_u8_wrap())
}

expect BigEndian.u32_at([0, 0, 1, 2, 9], 0) == Ok(258)
expect BigEndian.u32_at([9, 0xDE, 0xAD, 0xBE, 0xEF], 1) == Ok(0xDEADBEEF)
expect BigEndian.u32_at([1, 2, 3], 0) == Err(OutOfBounds)
expect BigEndian.u32_bytes(0xDEADBEEF) == [0xDE, 0xAD, 0xBE, 0xEF]
