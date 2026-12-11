## TOML byte positions, whitespace, keys and single-line strings.
import JsonStrings

TomlLex :: [].{
	Err : [InvalidToml(U64), UnsupportedToml(U64)]
	quoted : Str -> Str
	quoted = |text| Str.from_utf8_lossy(Str.to_utf8(JsonStrings.quote(text)).fold([], |out, byte| if (byte == 127) out.concat(Str.to_utf8("\\u007f")) else out.append(byte)))
	horizontal : List(U8), U64 -> U64
	horizontal = |bytes, pos| match bytes.get(pos) {
		Ok(' ') | Ok('\t') => horizontal(bytes, pos + 1)
		_ => pos
	}

	skip : List(U8), U64 -> Try(U64, Err)
	skip = |bytes, pos| match bytes.get(pos) {
		Ok(' ') | Ok('\t') | Ok('\n') => skip(bytes, pos + 1)
		Ok('\r') if bytes.get(pos + 1) == Ok('\n') => skip(bytes, pos + 2)
		Ok('#') => comment(bytes, pos + 1)
		_ => Ok(pos)
	}

	key : List(U8), U64, List(Str) -> Try((List(Str), U64), Err)
	key = |bytes, pos, parts| {
		_ = (if (parts.len() < 128) Ok({}) else Err(InvalidToml(pos)))?
		(name, next) = match bytes.get(pos) {
			Ok('"') | Ok('\'') => string(bytes, pos)
			_ => {
				end = bare_end(bytes, pos)
				if (end == pos) Err(InvalidToml(pos)) else Ok((Str.from_utf8_lossy(bytes.sublist({ start: pos, len: end - pos })), end))
			}
		}?
		after = horizontal(bytes, next)
		if (bytes.get(after) == Ok('.')) key(bytes, horizontal(bytes, after + 1), parts.append(name)) else Ok((parts.append(name), after))
	}

	string : List(U8), U64 -> Try((Str, U64), Err)
	string = |bytes, pos| {
		quote = bytes.get(pos) ? |_| InvalidToml(pos)
		_ = (if (bytes.get(pos + 1) == Ok(quote) and bytes.get(pos + 2) == Ok(quote)) Err(UnsupportedToml(pos)) else Ok({}))?
		collect(bytes, pos + 1, quote, [])
	}
}

comment : List(U8), U64 -> Try(U64, TomlLex.Err)
comment = |bytes, pos| match bytes.get(pos) {
	Err(_) | Ok('\n') | Ok('\r') => TomlLex.skip(bytes, pos)
	Ok(byte) if (byte < 32 and byte != '\t') or byte == 127 => Err(InvalidToml(pos))
	_ => comment(bytes, pos + 1)
}

bare_end : List(U8), U64 -> U64
bare_end = |bytes, pos| match bytes.get(pos) {
	Ok(byte) if (byte >= 'a' and byte <= 'z') or (byte >= 'A' and byte <= 'Z') or (byte >= '0' and byte <= '9') or byte == '_' or byte == '-' => bare_end(bytes, pos + 1)
	_ => pos
}

collect : List(U8), U64, U8, List(U8) -> Try((Str, U64), TomlLex.Err)
collect = |bytes, pos, quote, out| match bytes.get(pos) {
	Ok(byte) if byte == quote => Ok((Str.from_utf8_lossy(out), pos + 1))
	Ok('\\') if quote == '"' => {
		(value, next) = escape(bytes, pos + 1)?
		collect(bytes, next, quote, out.concat(value))
	}
	Ok(byte) if (byte >= 32 and byte != 127) or byte == '\t' => collect(bytes, pos + 1, quote, out.append(byte))
	_ => Err(InvalidToml(pos))
}

escape : List(U8), U64 -> Try((List(U8), U64), TomlLex.Err)
escape = |bytes, pos| match bytes.get(pos) {
	Ok('b') => Ok(([8], pos + 1))
	Ok('t') => Ok(([9], pos + 1))
	Ok('n') => Ok(([10], pos + 1))
	Ok('f') => Ok(([12], pos + 1))
	Ok('r') => Ok(([13], pos + 1))
	Ok('"') => Ok((['"'], pos + 1))
	Ok('\\') => Ok((['\\'], pos + 1))
	Ok('u') | Ok('U') => {
		count = if (bytes.get(pos) == Ok('u')) 4 else 8
		digits = bytes.sublist({ start: pos + 1, len: count })
		_ = (if (digits.len() == count) Ok({}) else Err(InvalidToml(pos)))?
		code = digits.fold_try(
			0.U32,
			|value, byte| {
				nibble = match byte {
					_ if byte >= '0' and byte <= '9' => Ok(byte - '0')
					_ if byte >= 'a' and byte <= 'f' => Ok(byte - 'a' + 10)
					_ if byte >= 'A' and byte <= 'F' => Ok(byte - 'A' + 10)
					_ => Err(InvalidToml(pos))
				}?
				Ok(value.shl_wrap(4).bitwise_or(nibble.to_u32()))
			},
		)?
		text = Str.from_utf32_be([24, 16, 8, 0].map(|shift| code.shr_zf_wrap(shift).to_u8_wrap())) ? |_| InvalidToml(pos)
		Ok((Str.to_utf8(text), pos + 1 + count))
	}
	_ => Err(InvalidToml(pos))
}
