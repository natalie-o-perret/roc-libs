## JSON strings, numbers and literals (RFC 8259). Each function takes the
## offset where the token starts and returns the offset right after it.
JsonScalars :: [].{
	Err : [InvalidJson(U64)]

	## `pos` is right after the opening quote.
	string : List(U8), U64 -> Try(U64, Err)
	string = |bytes, pos| match bytes.get(pos) {
		Ok('"') => Ok(pos + 1)
		Ok('\\') => match bytes.get(pos + 1) {
			Ok('"') | Ok('\\') | Ok('/') | Ok('b') | Ok('f') | Ok('n') | Ok('r') | Ok('t') => string(bytes, pos + 2)
			Ok('u') => if (is_hex4(bytes, pos + 2)) string(bytes, pos + 6) else Err(InvalidJson(pos))
			_ => Err(InvalidJson(pos))
		}
		Ok(byte) => if (byte < 0x20) Err(InvalidJson(pos)) else string(bytes, pos + 1)
		Err(OutOfBounds) => Err(InvalidJson(pos))
	}

	## `-? (0 | [1-9][0-9]*) (. [0-9]+)? ([eE] [+-]? [0-9]+)?`
	number : List(U8), U64 -> Try(U64, Err)
	number = |bytes, pos| {
		start = match bytes.get(pos) {
			Ok('-') => pos + 1
			_ => pos
		}
		after_int = match bytes.get(start) {
			Ok('0') => Ok(start + 1)
			_ => some_digits(bytes, start)
		}?
		after_fraction = match bytes.get(after_int) {
			Ok('.') => some_digits(bytes, after_int + 1)
			_ => Ok(after_int)
		}?
		match bytes.get(after_fraction) {
			Ok('e') | Ok('E') => exponent(bytes, after_fraction + 1)
			_ => Ok(after_fraction)
		}
	}

	## `true`, `false` or `null`.
	literal : List(U8), U64, Str -> Try(U64, Err)
	literal = |bytes, pos, word| {
		expected = Str.to_utf8(word)
		if (bytes.sublist({ start: pos, len: expected.len() }) == expected) Ok(pos + expected.len()) else Err(InvalidJson(pos))
	}

	is_digit : U8 -> Bool
	is_digit = |byte| byte >= '0' and byte <= '9'
}

exponent : List(U8), U64 -> Try(U64, JsonScalars.Err)
exponent = |bytes, pos| match bytes.get(pos) {
	Ok('+') | Ok('-') => some_digits(bytes, pos + 1)
	_ => some_digits(bytes, pos)
}

## At least one digit.
some_digits : List(U8), U64 -> Try(U64, JsonScalars.Err)
some_digits = |bytes, pos| {
	end = digits(bytes, pos)
	if (end > pos) Ok(end) else Err(InvalidJson(pos))
}

digits : List(U8), U64 -> U64
digits = |bytes, pos| match bytes.get(pos) {
	Ok(byte) => if (JsonScalars.is_digit(byte)) digits(bytes, pos + 1) else pos
	Err(OutOfBounds) => pos
}

is_hex4 : List(U8), U64 -> Bool
is_hex4 = |bytes, pos| {
	quad = bytes.sublist({ start: pos, len: 4 })
	quad.len() == 4 and quad.all(|byte| JsonScalars.is_digit(byte) or (byte >= 'a' and byte <= 'f') or (byte >= 'A' and byte <= 'F'))
}

num = |text| JsonScalars.number(Str.to_utf8(text), 0)

str = |text| JsonScalars.string(Str.to_utf8(text), 1)

expect [num("0"), num("-12"), num("3.25"), num("1e9"), num("-0.5E-3"), num("2e+1")] == [Ok(1), Ok(3), Ok(4), Ok(3), Ok(7), Ok(4)]
expect [num("01"), num("-"), num("1."), num(".5"), num("1e"), num("+1")] == [Ok(1), Err(InvalidJson(1)), Err(InvalidJson(2)), Err(InvalidJson(0)), Err(InvalidJson(2)), Err(InvalidJson(0))]
expect [str("\"a\""), str("\"\\n\\u00e9\\\"\""), str("\"x")] == [Ok(3), Ok(12), Err(InvalidJson(2))]
expect [str("\"\\x\""), str("\"\\u12G4\""), str("\"\t\"")] == [Err(InvalidJson(1)), Err(InvalidJson(1)), Err(InvalidJson(1))]
expect JsonScalars.literal(Str.to_utf8("true"), 0, "true") == Ok(4)
expect JsonScalars.literal(Str.to_utf8("tru"), 0, "true") == Err(InvalidJson(0))
