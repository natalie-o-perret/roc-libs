## Bencode integers `i<n>e` and byte string lengths `<n>:`, strictly.
import Value

Scalars :: [].{

	## An integer after its `i`. Rejects `-0`, a `+`, leading zeros and `ie`.
	integer : List(U8), U64 -> Try((I64, U64), Value.DecodeErr)
	integer = |bytes, start| {
		{ text, next } = text_until(bytes, start, 'e')?
		digits = match text {
			['-', .. as rest] => rest
			_ => text
		}
		if (text == ['-', '0'] or is_digits(digits).not() or has_leading_zero(digits))
			Err(InvalidInteger(start))
		else
			I64.from_utf8_prefix(text).map_ok(|parsed| (parsed.value, next)).map_err(|_| InvalidInteger(start))
	}

	## A byte string: `<length>:<bytes>`.
	byte_string : List(U8), U64 -> Try((List(U8), U64), Value.DecodeErr)
	byte_string = |bytes, start| {
		{ text, next } = text_until(bytes, start, ':')?
		valid = is_digits(text) and has_leading_zero(text).not()
		count = if valid {
			U64.from_utf8_prefix(text).map_ok(|parsed| parsed.value).map_err(|_| InvalidLength(start))?
		} else {
			# Keep the existing error for invalid UTF-8 in the length prefix.
			_ = Str.from_utf8(text) ? |_| InvalidInteger(start)
			Err(InvalidLength(start))?
		}
		# compare against what's left, so a huge length can't overflow
		if (count > bytes.len() - next)
			Err(UnexpectedEnd)
		else
			Ok((bytes.sublist({ start: next, len: count }), next + count))
	}

	is_digit : U8 -> Bool
	is_digit = |byte| byte >= '0' and byte <= '9'
}

## The text between `start` and the next `terminator`, and the offset after it.
text_until : List(U8), U64, U8 -> Try({ text : List(U8), next : U64 }, Value.DecodeErr)
text_until = |bytes, start, terminator| {
	rest = bytes.drop_first(start)
	len = rest.find_first_index(|byte| byte == terminator).map_err(|_| UnexpectedEnd)?
	text = rest.take_first(len)
	Ok({ text, next: start + len + 1 })
}

is_digits : List(U8) -> Bool
is_digits = |text| text.is_empty().not() and text.all(Scalars.is_digit)

has_leading_zero : List(U8) -> Bool
has_leading_zero = |digits| digits.first() == Ok('0') and digits.len() > 1

int_of = |text| Scalars.integer(Str.to_utf8(text), 0)

expect int_of("42e") == Ok((42, 3))
expect int_of("-7e") == Ok((-7, 3))
expect int_of("0e") == Ok((0, 2))
expect int_of("-0e") == Err(InvalidInteger(0))
expect int_of("03e") == Err(InvalidInteger(0))
expect int_of("+3e") == Err(InvalidInteger(0))
expect int_of("e") == Err(InvalidInteger(0))
expect int_of("42") == Err(UnexpectedEnd)
expect Scalars.byte_string(Str.to_utf8("4:spam"), 0) == Ok((Str.to_utf8("spam"), 6))
expect Scalars.byte_string(Str.to_utf8("0:"), 0) == Ok(([], 2))
expect Scalars.byte_string(Str.to_utf8("04:spam"), 0) == Err(InvalidLength(0))
expect Scalars.byte_string(Str.to_utf8("5:spam"), 0) == Err(UnexpectedEnd)
expect Scalars.byte_string([0x33, 0x3A, 0x00, 0xFF, 0x10], 0) == Ok(([0x00, 0xFF, 0x10], 5))
expect int_of("9223372036854775807e") == Ok((9_223_372_036_854_775_807, 20))
expect int_of("-9223372036854775808e") == Ok((-9_223_372_036_854_775_808, 21))
expect ["9223372036854775808e", "-9223372036854775809e", "0x10e", "1_0e", "1.0e", "-00e", "-e"].map(int_of) == List.repeat(Err(InvalidInteger(0)), 7)
expect Scalars.integer(Str.to_utf8("xx-7e!"), 2) == Ok((-7, 5))
expect Scalars.integer([0xFF, 'e'], 0) == Err(InvalidInteger(0))
expect Scalars.integer([0xFF], 0) == Err(UnexpectedEnd)
expect ["18446744073709551616:", "0x10:", "1_0:", "1e2:", "+1:", "-1:", ":"].map(|text| Scalars.byte_string(Str.to_utf8(text), 0)) == List.repeat(Err(InvalidLength(0)), 7)
expect Scalars.byte_string(Str.to_utf8("18446744073709551615:"), 0) == Err(UnexpectedEnd)
expect Scalars.byte_string(Str.to_utf8("xx3:foo!"), 2) == Ok((Str.to_utf8("foo"), 7))
expect Scalars.byte_string([0, 0xFF, ':'], 1) == Err(InvalidInteger(1))
expect Scalars.byte_string([0xFF], 0) == Err(UnexpectedEnd)
