## Which pieces a peer has: bit `i` of the bytes, high bit first (BEP 3).
Bitfield := { bytes : List(U8) }.{

	## All pieces missing.
	empty : U64 -> Bitfield
	empty = |pieces| of_bytes(List.repeat(0, byte_count(pieces)))

	## A bitfield message from a peer, for a torrent of `pieces` pieces.
	## The spare bits after the last piece must be zero.
	from_bytes : List(U8), U64 -> Try(Bitfield, [WrongLength({ got : U64, want : U64 }), SpareBitsSet])
	from_bytes = |bytes, pieces| {
		want = byte_count(pieces)
		used = pieces.rem_by(8).to_u8_wrap()
		spare_mask = match used {
			0 => 0
			_ => U8.shr_zf_wrap(0xFF, used)
		}
		match (bytes.len() == want, bytes.last().ok_or(0).bitwise_and(spare_mask) == 0) {
			(False, _) => Err(WrongLength({ got: bytes.len(), want }))
			(True, False) => Err(SpareBitsSet)
			(True, True) => Ok(of_bytes(bytes))
		}
	}

	contains : Bitfield, U64 -> Bool
	contains = |field, index| match field.bytes.get(index // 8) {
		Ok(byte) => byte.shr_zf_wrap(bit_shift(index)).bitwise_and(1) == 1
		Err(OutOfBounds) => False
	}

	## Out-of-range indexes leave the bitfield unchanged.
	set : Bitfield, U64 -> Bitfield
	set = |field, index| of_bytes(field.bytes.update(index // 8, |byte| byte.bitwise_or(U8.shl_wrap(1, bit_shift(index)))).ok_or(field.bytes))

	count : Bitfield -> U64
	count = |field| field.bytes.map(|byte| byte.count_one_bits().to_u64()).sum()

	of_bytes : List(U8) -> Bitfield
	of_bytes = |bytes| { bytes: bytes }

	is_eq : Bitfield, Bitfield -> Bool
	is_eq = |left, right| left.bytes == right.bytes
}

byte_count : U64 -> U64
byte_count = |pieces| (pieces + 7) // 8

bit_shift : U64 -> U8
bit_shift = |index| (7 - index.rem_by(8)).to_u8_wrap()

expect [Bitfield.empty(0).bytes, Bitfield.empty(1).bytes, Bitfield.empty(9).bytes] == [[], [0], [0, 0]]
expect Bitfield.empty(16).set(0).bytes == [0x80, 0]
expect Bitfield.empty(16).set(0).set(7).set(8).bytes == [0x81, 0x80]
expect Bitfield.empty(16).set(8).contains(8) and Bitfield.empty(16).set(8).contains(9).not()
expect Bitfield.empty(8).contains(99).not() and Bitfield.empty(8).set(99).count() == 0
expect Bitfield.empty(24).set(1).set(5).set(20).count() == 3
expect Bitfield.from_bytes([0xFF, 0xC0], 10) == Ok(Bitfield.of_bytes([0xFF, 0xC0]))
expect Bitfield.from_bytes([0xFF, 0xE0], 10) == Err(SpareBitsSet)
expect Bitfield.from_bytes([0xFF], 10) == Err(WrongLength({ got: 1, want: 2 }))
expect Bitfield.from_bytes([0xFF], 8) == Ok(Bitfield.of_bytes([0xFF]))
