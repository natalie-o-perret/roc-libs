## Fixed-width Unicode scalar escapes shared by TOML and YAML strings.
UnicodeHex :: [].{
	read : List(U8) -> Try(Str, [InvalidEscape])
	read = |digits| {
		_ = (if ([2, 4, 8].contains(digits.len())) Ok({}) else Err(InvalidEscape))?
		code = digits.fold_try(
			0.U32,
			|value, byte| {
				nibble = match byte {
					_ if byte >= '0' and byte <= '9' => Ok(byte - '0')
					_ if byte >= 'a' and byte <= 'f' => Ok(byte - 'a' + 10)
					_ if byte >= 'A' and byte <= 'F' => Ok(byte - 'A' + 10)
					_ => Err(InvalidEscape)
				}?
				Ok(value.shl_wrap(4).bitwise_or(nibble.to_u32()))
			},
		)?
		Str.from_utf32_be([24, 16, 8, 0].map(|shift| code.shr_zf_wrap(shift).to_u8_wrap())).map_err(|_| InvalidEscape)
	}
}

expect UnicodeHex.read(Str.to_utf8("00e9")) == Ok("é")
expect UnicodeHex.read(Str.to_utf8("0001F600")) == Ok("😀")
expect ["d800", "00110000", "0G", "123"].all(|digits| UnicodeHex.read(Str.to_utf8(digits)) == Err(InvalidEscape))
