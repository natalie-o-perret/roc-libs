## TOML 1.1 adds \e and two-digit Unicode \x escapes.
import UnicodeHex
TomlStrings :: [].{
	Version : [V1_0, V1_1]
	Err : [InvalidToml(U64), UnsupportedToml(U64), TooDeep]
	read : List(U8), U64, Version -> Try((Str, U64), Err)
	read = |bytes, pos, version| {
		quote = bytes.get(pos) ? |_| InvalidToml(pos)
		_ = (if (bytes.get(pos + 1) == Ok(quote) and bytes.get(pos + 2) == Ok(quote)) Err(UnsupportedToml(pos)) else Ok({}))?
		collect(bytes, pos + 1, quote, version, [])
	}
}

collect : List(U8), U64, U8, TomlStrings.Version, List(U8) -> Try((Str, U64), TomlStrings.Err)
collect = |bytes, pos, quote, version, out| match bytes.get(pos) {
	Ok(byte) if byte == quote => Ok((Str.from_utf8_lossy(out), pos + 1))
	Ok('\\') if quote == '"' => {
		(value, next) = escape(bytes, pos + 1, version)?
		collect(bytes, next, quote, version, out.concat(value))
	}
	Ok(byte) if (byte >= 32 and byte != 127) or byte == '\t' => collect(bytes, pos + 1, quote, version, out.append(byte))
	_ => Err(InvalidToml(pos))
}

escape : List(U8), U64, TomlStrings.Version -> Try((List(U8), U64), TomlStrings.Err)
escape = |bytes, pos, version| match bytes.get(pos) {
	Ok('b') => Ok(([8], pos + 1))
	Ok('t') => Ok(([9], pos + 1))
	Ok('n') => Ok(([10], pos + 1))
	Ok('f') => Ok(([12], pos + 1))
	Ok('r') => Ok(([13], pos + 1))
	Ok('e') if version == V1_1 => Ok(([27], pos + 1))
	Ok('"') => Ok((['"'], pos + 1))
	Ok('\\') => Ok((['\\'], pos + 1))
	Ok('u') | Ok('U') => unicode(bytes, pos, if (bytes.get(pos) == Ok('u')) 4 else 8)
	Ok('x') if version == V1_1 => unicode(bytes, pos, 2)
	_ => Err(InvalidToml(pos))
}

unicode : List(U8), U64, U64 -> Try((List(U8), U64), TomlStrings.Err)
unicode = |bytes, pos, count| {
	digits = bytes.sublist({ start: pos + 1, len: count })
	_ = (if (digits.len() == count) Ok({}) else Err(InvalidToml(pos)))?
	text = UnicodeHex.read(digits) ? |_| InvalidToml(pos)
	Ok((Str.to_utf8(text), pos + 1 + count))
}
