## Check that bytes are exactly one JSON value (RFC 8259), like Go's json.Valid.
import JsonGrammar

JsonValidator :: [].{
	Version : [Rfc4627, Rfc7159, Rfc8259]

	## UTF-8 syntax validation, independent of the value tree's representability.
	check_version : List(U8), Version -> Try({}, [InvalidJson(U64), InvalidUtf8(U64), TooDeep])
	check_version = |bytes, version| {
		_ = Str.from_utf8(bytes) ? |BadUtf8(info)| InvalidUtf8(info.index)
		_ = JsonGrammar.check(bytes).map_err(
			|err| match err {
				InvalidJson(pos) => InvalidJson(pos)
				DepthExceeded(_) => TooDeep
			},
		)?
		pos = JsonGrammar.start(bytes)
		if (version == Rfc4627 and bytes.get(pos) != Ok('{') and bytes.get(pos) != Ok('[')) Err(InvalidJson(pos)) else Ok({})
	}

	## `Err(InvalidJson(offset))` points at the first byte that doesn't fit.
	## Nesting is capped at 10000 levels, like Go's encoding/json.
	check : List(U8) -> Try({}, [InvalidJson(U64)])
	check = |bytes| JsonGrammar.check(bytes).map_err(
		|err| match err {
			InvalidJson(pos) => InvalidJson(pos)
			DepthExceeded(pos) => InvalidJson(pos)
		},
	)

	is_valid : List(U8) -> Bool
	is_valid = |bytes| check(bytes).is_ok()
}

check_str = |text| JsonValidator.check(Str.to_utf8(text))

expect [check_str(" {\"a\": [1, -2.5e3, true, null, \"x\"], \"b\": {}} "), check_str("[]"), check_str("\"s\""), check_str("0")] == [Ok({}), Ok({}), Ok({}), Ok({})]
expect [check_str(""), check_str("[1,]"), check_str("{\"a\":1,}"), check_str("{a:1}"), check_str("['x']")] == [Err(InvalidJson(0)), Err(InvalidJson(3)), Err(InvalidJson(7)), Err(InvalidJson(1)), Err(InvalidJson(1))]
expect [check_str("{} x"), check_str("[1 2]"), check_str("{\"a\" 1}"), check_str("nul")] == [Err(InvalidJson(3)), Err(InvalidJson(3)), Err(InvalidJson(5)), Err(InvalidJson(0))]
expect check_str(Str.repeat("[", 10000).concat(Str.repeat("]", 10000))) == Ok({})
expect check_str(Str.repeat("[", 10001).concat(Str.repeat("]", 10001))) == Err(InvalidJson(10000))
