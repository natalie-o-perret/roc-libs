## Bencode integers `i<n>e` and byte string lengths `<n>:`, strictly.
import Bencoded

Scalars :: [].{

	## An integer after its `i`. Rejects `-0`, a `+`, leading zeros and `ie`.
	integer : List(U8), U64 -> Try((I64, U64), Bencoded.DecodeErr)
	integer = |bytes, start| {
		{ text, next } = text_until(bytes, start, 'e')?
		digits = text.drop_prefix("-")
		if (text == "-0" or is_digits(digits).not() or has_leading_zero(digits))
			Err(InvalidInteger(start))
		else
			I64.from_str(text).map_ok(|number| (number, next)).map_err(|_| InvalidInteger(start))
	}

	## A byte string: `<length>:<bytes>`.
	byte_string : List(U8), U64 -> Try((List(U8), U64), Bencoded.DecodeErr)
	byte_string = |bytes, start| {
		{ text, next } = text_until(bytes, start, ':')?
		valid = is_digits(text) and has_leading_zero(text).not()
		count = (if (valid) U64.from_str(text) else Err(BadNumStr)) ? |_| InvalidLength(start)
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
text_until : List(U8), U64, U8 -> Try({ text : Str, next : U64 }, Bencoded.DecodeErr)
text_until = |bytes, start, terminator| {
	rest = bytes.drop_first(start)
	len = rest.find_first_index(|byte| byte == terminator).map_err(|_| UnexpectedEnd)?
	text = Str.from_utf8(rest.sublist({ start: 0, len })).map_err(|_| InvalidInteger(start))?
	Ok({ text, next: start + len + 1 })
}

is_digits : Str -> Bool
is_digits = |text| text != "" and Str.to_utf8(text).all(Scalars.is_digit)

has_leading_zero : Str -> Bool
has_leading_zero = |digits| digits.starts_with("0") and digits != "0"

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
