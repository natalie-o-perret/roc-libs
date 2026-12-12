import DataValue
import JsonValidator
import TomlLex

TomlNumber :: [].{
	read : Str, U64 -> Try(DataValue, TomlLex.Err)
	read = |token, pos| {
		bytes = Str.to_utf8(token)
		base = radix(token)
		_ = underscores(bytes, base, pos)?
		clean = Str.from_utf8_lossy(bytes.keep_if(|byte| byte != '_'))
		match clean {
			"true" => Ok(Boolean(True))
			"false" => Ok(Boolean(False))
			_ if clean.starts_with("0x") or clean.starts_with("0o") or clean.starts_with("0b") => based(clean, base, pos)
			_ => decimal(clean, bytes, pos)
		}
	}
}

radix : Str -> U8
radix = |token| match Str.to_utf8(token).take_first(2) {
	['0', 'x'] => 16
	['0', 'o'] => 8
	['0', 'b'] => 2
	_ => 10
}

underscores : List(U8), U8, U64 -> Try({}, TomlLex.Err)
underscores = |bytes, base, pos| bytes
	.map_with_index(|byte, index| (byte, index))
	.fold_try(
		{},
		|_, (byte, index)| {
			if byte != '_' {
				return Ok({})
			}
			before = bytes.get(if (index > 0) index - 1 else 0)
			after = bytes.get(index + 1)
			if index == 0 or !digit(before, base) or !digit(after, base) {
				return Err(InvalidToml(pos + index))
			}
			Ok({})
		},
	)

based : Str, U8, U64 -> Try(DataValue, TomlLex.Err)
based = |clean, base, pos| {
	digits = Str.to_utf8(clean).drop_first(2)
	if digits.is_empty() or !digits.all(|byte| digit(Ok(byte), base)) {
		return Err(InvalidToml(pos))
	}
	value = I64.from_str(clean) ? |_| UnsupportedToml(pos)
	Ok(Number(value.to_str()))
}

decimal : Str, List(U8), U64 -> Try(DataValue, TomlLex.Err)
decimal = |clean, bytes, pos| {
	normal = if (clean.starts_with("+")) Str.from_utf8_lossy(Str.to_utf8(clean).drop_first(1)) else clean
	potential_date = normal.contains(":") or (bytes.len() >= 5 and bytes.get(4) == Ok('-'))
	if potential_date or ["inf", "-inf", "nan", "-nan"].contains(normal) {
		return Err(UnsupportedToml(pos))
	}
	if !JsonValidator.is_valid(Str.to_utf8(normal)) or !numeric_start(normal) {
		return Err(InvalidToml(pos))
	}
	fractional = normal.contains(".") or normal.contains("e") or normal.contains("E")
	if !fractional {
		_ = I64.from_str(normal) ? |_| UnsupportedToml(pos)
	}
	Ok(Number(normal))
}

digit : Try(U8, [OutOfBounds]), U8 -> Bool
digit = |byte, base| match byte {
	Ok(value) => (value >= '0' and value <= '9' and value - '0' < base) or (base == 16 and ((value >= 'a' and value <= 'f') or (value >= 'A' and value <= 'F')))
	_ => False
}

numeric_start : Str -> Bool
numeric_start = |token| match Str.to_utf8(token) {
	[byte, ..] => byte == '-' or (byte >= '0' and byte <= '9')
	_ => False
}
