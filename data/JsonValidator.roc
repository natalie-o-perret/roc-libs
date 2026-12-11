## Check that bytes are exactly one JSON value (RFC 8259), like Go's json.Valid.
import JsonScalars

JsonValidator :: [].{
	Version : [Rfc4627, Rfc7159, Rfc8259]

	## UTF-8 syntax validation, independent of the value tree's representability.
	check_version : List(U8), Version -> Try({}, [InvalidJson(U64), InvalidUtf8(U64)])
	check_version = |bytes, version| {
		_ = Str.from_utf8(bytes) ? |BadUtf8(info)| InvalidUtf8(info.index)
		_ = check(bytes)?
		pos = skip_space(bytes, 0)
		if (version == Rfc4627 and bytes.get(pos) != Ok('{') and bytes.get(pos) != Ok('[')) Err(InvalidJson(pos)) else Ok({})
	}

	## `Err(InvalidJson(offset))` points at the first byte that doesn't fit.
	## Nesting is capped at 10000 levels, like Go's encoding/json.
	check : List(U8) -> Try({}, [InvalidJson(U64)])
	check = |bytes| {
		end = skip_space(bytes, value(bytes, skip_space(bytes, 0), 0)?)
		if (end == bytes.len()) Ok({}) else Err(InvalidJson(end))
	}

	is_valid : List(U8) -> Bool
	is_valid = |bytes| check(bytes).is_ok()
}

max_depth : U64
max_depth = 10000

value : List(U8), U64, U64 -> Try(U64, JsonScalars.Err)
value = |bytes, pos, depth| match (bytes.get(pos), depth < max_depth) {
	(Ok('{'), True) => object(bytes, skip_space(bytes, pos + 1), depth + 1)
	(Ok('['), True) => array(bytes, skip_space(bytes, pos + 1), depth + 1)
	(Ok('"'), _) => JsonScalars.string(bytes, pos + 1)
	(Ok('t'), _) => JsonScalars.literal(bytes, pos, "true")
	(Ok('f'), _) => JsonScalars.literal(bytes, pos, "false")
	(Ok('n'), _) => JsonScalars.literal(bytes, pos, "null")
	(Ok('-'), _) => JsonScalars.number(bytes, pos)
	(Ok(byte), _) => if (JsonScalars.is_digit(byte)) JsonScalars.number(bytes, pos) else Err(InvalidJson(pos))
	(Err(OutOfBounds), _) => Err(InvalidJson(pos))
}

array : List(U8), U64, U64 -> Try(U64, JsonScalars.Err)
array = |bytes, pos, depth| match bytes.get(pos) {
	Ok(']') => Ok(pos + 1)
	_ => elements(bytes, pos, depth)
}

elements : List(U8), U64, U64 -> Try(U64, JsonScalars.Err)
elements = |bytes, pos, depth| {
	after = skip_space(bytes, value(bytes, pos, depth)?)
	match bytes.get(after) {
		Ok(',') => elements(bytes, skip_space(bytes, after + 1), depth)
		Ok(']') => Ok(after + 1)
		_ => Err(InvalidJson(after))
	}
}

object : List(U8), U64, U64 -> Try(U64, JsonScalars.Err)
object = |bytes, pos, depth| match bytes.get(pos) {
	Ok('}') => Ok(pos + 1)
	_ => members(bytes, pos, depth)
}

## `"key": value`, then `,` and more, or `}`.
members : List(U8), U64, U64 -> Try(U64, JsonScalars.Err)
members = |bytes, pos, depth| {
	key_end = JsonScalars.string(bytes, expect_byte(bytes, pos, '"')?)?
	value_start = expect_byte(bytes, skip_space(bytes, key_end), ':')?
	after = skip_space(bytes, value(bytes, skip_space(bytes, value_start), depth)?)
	match bytes.get(after) {
		Ok(',') => members(bytes, skip_space(bytes, after + 1), depth)
		Ok('}') => Ok(after + 1)
		_ => Err(InvalidJson(after))
	}
}

expect_byte : List(U8), U64, U8 -> Try(U64, JsonScalars.Err)
expect_byte = |bytes, pos, wanted| match bytes.get(pos) {
	Ok(byte) => if (byte == wanted) Ok(pos + 1) else Err(InvalidJson(pos))
	Err(OutOfBounds) => Err(InvalidJson(pos))
}

skip_space : List(U8), U64 -> U64
skip_space = |bytes, pos| match bytes.get(pos) {
	Ok(' ') | Ok('\t') | Ok('\n') | Ok('\r') => skip_space(bytes, pos + 1)
	_ => pos
}

check_str = |text| JsonValidator.check(Str.to_utf8(text))

expect [check_str(" {\"a\": [1, -2.5e3, true, null, \"x\"], \"b\": {}} "), check_str("[]"), check_str("\"s\""), check_str("0")] == [Ok({}), Ok({}), Ok({}), Ok({})]
expect [check_str(""), check_str("[1,]"), check_str("{\"a\":1,}"), check_str("{a:1}"), check_str("['x']")] == [Err(InvalidJson(0)), Err(InvalidJson(3)), Err(InvalidJson(7)), Err(InvalidJson(1)), Err(InvalidJson(1))]
expect [check_str("{} x"), check_str("[1 2]"), check_str("{\"a\" 1}"), check_str("nul")] == [Err(InvalidJson(3)), Err(InvalidJson(3)), Err(InvalidJson(5)), Err(InvalidJson(0))]
expect check_str(Str.repeat("[", 10000).concat(Str.repeat("]", 10000))) == Ok({})
expect check_str(Str.repeat("[", 10001).concat(Str.repeat("]", 10001))) == Err(InvalidJson(10000))
