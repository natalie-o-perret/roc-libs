## Base64 (RFC 4648), the standard alphabet with `=` padding.
Base64 :: [].{

	encode : List(U8) -> Str
	encode = |bytes| Str.from_utf8_lossy(bytes.chunks_of(3).join_map(encode_chunk))

	## Strict: the length must be a multiple of 4, `=` only at the very end.
	## `InvalidBase64(offset)` points at the 1st 4-character group that's wrong.
	decode : Str -> Try(List(U8), [InvalidBase64(U64)])
	decode = |text| {
		quads = Str.to_utf8(text).chunks_of(4)
		last = quads.len().minus_saturated(1)
		quads.map_with_index(|quad, index| decode_quad(quad, index == last).map_err(|_| InvalidBase64(index * 4))).map_try(|decoded| decoded).map_ok(List.join)
	}
}

alphabet : List(U8)
alphabet = Str.to_utf8("ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/")

symbol : U32, U8 -> U8
symbol = |group, shift| alphabet.get(group.shr_zf_wrap(shift).bitwise_and(63).to_u64()).ok_or('=')

encode_chunk : List(U8) -> List(U8)
encode_chunk = |chunk| {
	group = chunk.fold(0.U32, |acc, byte| acc.shl_wrap(8).bitwise_or(byte.to_u32())).shl_wrap((3 - chunk.len().to_u8_wrap()) * 8)
	match chunk.len() {
		3 => [symbol(group, 18), symbol(group, 12), symbol(group, 6), symbol(group, 0)]
		2 => [symbol(group, 18), symbol(group, 12), symbol(group, 6), '=']
		_ => [symbol(group, 18), symbol(group, 12), '=', '=']
	}
}

## One group of 4 characters into 1 to 3 bytes. Padding only fits the last one.
decode_quad : List(U8), Bool -> Try(List(U8), [Invalid])
decode_quad = |quad, last| match (quad, last) {
	([first, second, '=', '='], True) => bytes_of([first, second, 'A', 'A'], 1)
	([first, second, third, '='], True) => bytes_of([first, second, third, 'A'], 2)
	([_, _, _, _], _) => bytes_of(quad, 3)
	_ => Err(Invalid)
}

bytes_of : List(U8), U64 -> Try(List(U8), [Invalid])
bytes_of = |quad, count| {
	group = quad.map_try(value_of)?.fold(0.U32, |acc, value| acc.shl_wrap(6).bitwise_or(value))
	Ok([16, 8, 0].map(|shift| group.shr_zf_wrap(shift).to_u8_wrap()).take_first(count))
}

value_of : U8 -> Try(U32, [Invalid])
value_of = |char| match char {
	_ if char >= 'A' and char <= 'Z' => Ok((char - 'A').to_u32())
	_ if char >= 'a' and char <= 'z' => Ok((char - 'a' + 26).to_u32())
	_ if char >= '0' and char <= '9' => Ok((char - '0' + 52).to_u32())
	'+' => Ok(62)
	'/' => Ok(63)
	_ => Err(Invalid)
}

expect ["", "f", "fo", "foo", "foob", "fooba", "foobar"].map(|text| Base64.encode(Str.to_utf8(text))) == ["", "Zg==", "Zm8=", "Zm9v", "Zm9vYg==", "Zm9vYmE=", "Zm9vYmFy"]
expect ["", "Zg==", "Zm8=", "Zm9v", "Zm9vYmFy"].map(Base64.decode) == ["", "f", "fo", "foo", "foobar"].map(|text| Ok(Str.to_utf8(text)))
expect Base64.decode(Base64.encode([0, 0xFF, 0x10, 0x80, 0x7F])) == Ok([0, 0xFF, 0x10, 0x80, 0x7F])
expect [Base64.decode("Zg="), Base64.decode("Zg==Zg=="), Base64.decode("Zm9v!A==")] == [Err(InvalidBase64(0)), Err(InvalidBase64(0)), Err(InvalidBase64(4))]
