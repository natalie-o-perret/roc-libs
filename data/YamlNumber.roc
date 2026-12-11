import DataValue
import YamlLex

YamlNumber :: [].{
	read : Str, U64 -> Try(DataValue, YamlLex.Err)
	read = |token, line| {
		bytes = Str.to_utf8(token)
		(radix, digits) = if (token.starts_with("0x")) (16.U8, bytes.drop_first(2)) else if (token.starts_with("0o")) (8, bytes.drop_first(2)) else (10, bytes)
		if radix != 10 and !digits.is_empty() and digits.all(|byte| digit(byte, radix)) {
			value = I64.from_str(token) ? |_| UnsupportedYaml(line)
			Ok(Number(value.to_str()))
		} else match decimal(bytes) {
			Present(value) => Ok(Number(value))
			Absent => Ok(String(token))
		}
	}
}

digit : U8, U8 -> Bool
digit = |byte, radix| (byte >= '0' and byte <= '9' and byte - '0' < radix) or (radix == 16 and ((byte >= 'a' and byte <= 'f') or (byte >= 'A' and byte <= 'F')))

digits_end : List(U8), U64 -> U64
digits_end = |bytes, pos| match bytes.get(pos) {
	Ok(byte) if digit(byte, 10) => digits_end(bytes, pos + 1)
	_ => pos
}

decimal : List(U8) -> [Absent, Present(Str)]
decimal = |bytes| {
	start = if (bytes.get(0) == Ok('+') or bytes.get(0) == Ok('-')) 1 else 0
	integer_end = digits_end(bytes, start)
	has_dot = bytes.get(integer_end) == Ok('.')
	fraction_start = if (has_dot) integer_end + 1 else integer_end
	fraction_end = digits_end(bytes, fraction_start)
	_ = if integer_end == start and fraction_end == fraction_start {
		return Absent
	} else {}
	has_exp = bytes.get(fraction_end) == Ok('e') or bytes.get(fraction_end) == Ok('E')
	exp_start = fraction_end + 1
	exp_digits = if (bytes.get(exp_start) == Ok('+') or bytes.get(exp_start) == Ok('-')) exp_start + 1 else exp_start
	end = if (has_exp) digits_end(bytes, exp_digits) else fraction_end
	_ = if end != bytes.len() or (has_exp and end == exp_digits) {
		return Absent
	} else {}
	integer = trim_zero(bytes.sublist({ start, len: integer_end - start }))
	fraction = if (has_dot) ".${if (fraction_end == fraction_start) "0" else Str.from_utf8_lossy(bytes.sublist({ start: fraction_start, len: fraction_end - fraction_start }))}" else ""
	exponent = if (has_exp) Str.from_utf8_lossy(bytes.drop_first(fraction_end)) else ""
	Present("${if (bytes.get(0) == Ok('-')) "-" else ""}${integer}${fraction}${exponent}")
}

trim_zero : List(U8) -> Str
trim_zero = |bytes| match bytes {
	[] => "0"
	['0', .. as rest] if !rest.is_empty() => trim_zero(rest)
	_ => Str.from_utf8_lossy(bytes)
}
