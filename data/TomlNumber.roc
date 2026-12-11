import DataValue
import JsonValidator
import TomlLex

TomlNumber :: [].{
	read : Str, U64 -> Try(DataValue, TomlLex.Err)
	read = |token, pos| {
		bytes = Str.to_utf8(token)
		radix = if (token.starts_with("0x")) 16 else if (token.starts_with("0o")) 8 else if (token.starts_with("0b")) 2 else 10
		_ = bytes.map_with_index(|byte, index| (byte, index)).fold_try(
			{},
			|_, (byte, index)| {
				if (byte != '_') Ok({}) else {
					before = bytes.get(if (index > 0) index - 1 else 0)
					after = bytes.get(index + 1)
					if (index > 0 and digit(before, radix) and digit(after, radix)) Ok({}) else Err(InvalidToml(pos + index))
				}
			},
		)?
		clean = Str.from_utf8_lossy(bytes.keep_if(|byte| byte != '_'))
		match clean {
			"true" => Ok(Boolean(True))
			"false" => Ok(Boolean(False))
			_ if clean.starts_with("0x") or clean.starts_with("0o") or clean.starts_with("0b") => {
				digits = Str.to_utf8(clean).drop_first(2)
				_ = (if (!digits.is_empty() and digits.all(|byte| digit(Ok(byte), radix))) Ok({}) else Err(InvalidToml(pos)))?
				value = I64.from_str(clean) ? |_| UnsupportedToml(pos)
				Ok(Number(value.to_str()))
			}
			_ => {
				normal = if (clean.starts_with("+")) Str.from_utf8_lossy(Str.to_utf8(clean).drop_first(1)) else clean
				potential_date = normal.contains(":") or (bytes.len() >= 5 and bytes.get(4) == Ok('-'))
				_ = (if (potential_date or ["inf", "-inf", "nan", "-nan"].contains(normal)) Err(UnsupportedToml(pos)) else Ok({}))?
				_ = (if (JsonValidator.is_valid(Str.to_utf8(normal)) and numeric_start(normal)) Ok({}) else Err(InvalidToml(pos)))?
				_ = (if (normal.contains(".") or normal.contains("e") or normal.contains("E")) Ok({}) else I64.from_str(normal).map_ok(|_| {}).map_err(|_| UnsupportedToml(pos)))?
				Ok(Number(normal))
			}
		}
	}
}

digit : Try(U8, [OutOfBounds]), U8 -> Bool
digit = |byte, radix| match byte {
	Ok(value) => (value >= '0' and value <= '9' and value - '0' < radix) or (radix == 16 and ((value >= 'a' and value <= 'f') or (value >= 'A' and value <= 'F')))
	_ => False
}

numeric_start : Str -> Bool
numeric_start = |token| match Str.to_utf8(token) {
	[byte, ..] => byte == '-' or (byte >= '0' and byte <= '9')
	_ => False
}
