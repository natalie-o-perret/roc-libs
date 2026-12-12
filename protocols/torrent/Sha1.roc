## SHA-1 (RFC 3174), only because BitTorrent v1 info hashes need it.
## Roc's builtin Crypto has SHA-256 and BLAKE3, not SHA-1. Don't use this
## for anything security-related: SHA-1 is broken for that.
import BigEndian

Sha1 :: [].{

	## The 20-byte digest of `message`.
	hash : List(U8) -> List(U8)
	hash = |message| {
		start = { a: 0x67452301, b: 0xEFCDAB89, c: 0x98BADCFE, d: 0x10325476, e: 0xC3D2E1F0 }
		digest = pad(message)
			.chunks_of(64)
			.fold(start, compress)
		[digest.a, digest.b, digest.c, digest.d, digest.e].join_map(BigEndian.u32_bytes)
	}

	## Lowercase hex, the usual way to show a digest.
	to_hex : List(U8) -> Str
	to_hex = |bytes| Str.from_utf8_lossy(bytes.join_map(|byte| [hex_digit(byte.shr_zf_wrap(4)), hex_digit(byte.bitwise_and(0x0F))]))
}

Words : { a : U32, b : U32, c : U32, d : U32, e : U32 }

## Append 0x80, zeros, then the bit length, up to a multiple of 64 bytes.
pad : List(U8) -> List(U8)
pad = |message| {
	len = message.len()
	zeros = (119 - len.rem_by(64)).rem_by(64)
	bit_len = len.times_wrap(8)
	length_bytes = [56, 48, 40, 32, 24, 16, 8, 0].map(|shift| bit_len.shr_zf_wrap(shift).to_u8_wrap())
	message.append(0x80)
		.concat(List.repeat(0, zeros))
		.concat(length_bytes)
}

compress : Words, List(U8) -> Words
compress = |digest, chunk| {
	words = schedule(chunk.chunks_of(4).map(|word| BigEndian.u32_at(word, 0).ok_or(0)))
	mixed = words.fold_with_index(digest, round)
	{ a: digest.a.plus_wrap(mixed.a), b: digest.b.plus_wrap(mixed.b), c: digest.c.plus_wrap(mixed.c), d: digest.d.plus_wrap(mixed.d), e: digest.e.plus_wrap(mixed.e) }
}

## Extend the 16 words of a chunk to 80.
schedule : List(U32) -> List(U32)
schedule = |words| {
	count = words.len()
	if (count >= 80)
		words
	else {
		back = |offset| words.get(count - offset).ok_or(0)
		mixed = back(3)
			.bitwise_xor(back(8))
			.bitwise_xor(back(14))
			.bitwise_xor(back(16))
		schedule(words.append(rotate_left(mixed, 1)))
	}
}

round : Words, U32, U64 -> Words
round = |state, word, index| {
	## 4 stages of 20 rounds, each with its own mixing function and constant.
	(mix, constant) = match index.div_trunc_by(20) {
		0 => (state.b.bitwise_and(state.c).bitwise_or(state.b.bitwise_not().bitwise_and(state.d)), 0x5A827999)
		1 => (state.b.bitwise_xor(state.c).bitwise_xor(state.d), 0x6ED9EBA1)
		2 => (
			state.b.bitwise_and(state.c)
				.bitwise_or(state.b.bitwise_and(state.d))
				.bitwise_or(state.c.bitwise_and(state.d)),
			0x8F1BBCDC,
		)
		_ => (state.b.bitwise_xor(state.c).bitwise_xor(state.d), 0xCA62C1D6)
	}
	next = rotate_left(state.a, 5)
		.plus_wrap(mix)
		.plus_wrap(state.e)
		.plus_wrap(constant)
		.plus_wrap(word)
	{ a: next, b: state.a, c: rotate_left(state.b, 30), d: state.c, e: state.d }
}

rotate_left : U32, U8 -> U32
rotate_left = |value, bits| value.shl_wrap(bits).bitwise_or(value.shr_zf_wrap(32 - bits))

hex_digit : U8 -> U8
hex_digit = |nibble| if (nibble < 10) '0' + nibble else 'a' + nibble - 10

digest_of = |text| Sha1.to_hex(Sha1.hash(Str.to_utf8(text)))

expect digest_of("") == "da39a3ee5e6b4b0d3255bfef95601890afd80709"
expect digest_of("abc") == "a9993e364706816aba3e25717850c26c9cd0d89d"
expect digest_of("abcdbcdecdefdefgefghfghighijhijkijkljklmklmnlmnomnopnopq") == "84983e441c3bd26ebaae4aa1f95129e5e54670f1"
expect digest_of(Str.repeat("a", 64)) == "0098ba824b5c16427bd7a1122a5a442a25ec644d"
expect digest_of(Str.repeat("a", 55)) == "c1c8bbdc22796e28c0e15163d20899b65621d65a"
expect digest_of(Str.repeat("a", 56)) == "c2db330f6083854c99d4b5bfb6e8f29f201be699"
