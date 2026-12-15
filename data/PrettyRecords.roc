import DataValue
import JsonCodec

PrettyRecords :: [].{
	ndjson : DataValue -> Try(Str, [InvalidNumber(Str), TooDeep])
	ndjson = |value| {
		rows = match value {
			Array(items) => items
			_ => [value]
		}
		rows.map_try(|item| JsonCodec.encode(item).map_ok(|text| text.concat("\n"))).map_ok(|out| Str.join_with(out, ""))
	}
	lines : DataValue -> Try(Str, [ExpectedScalars, InvalidNumber(Str), TooDeep])
	lines = |value| {
		rows = match value {
			Array(items) => items
			_ => [value]
		}
		rows.map_try(
			|item| {
				text = match item {
					String(string) => string
					Array(_) | Object(_) => return Err(ExpectedScalars)
					_ => JsonCodec.encode(item)?
				}
				Ok(if (text.ends_with("\n")) text else text.concat("\n"))
			},
		).map_ok(|out| Str.join_with(out, ""))
	}
}

expect PrettyRecords.ndjson(Array([Number("1e400"), String("x")])) == Ok("1e400\n\"x\"\n")
expect PrettyRecords.ndjson(Array([])) == Ok("")
expect PrettyRecords.lines(Array([String(""), String("a\n"), Null, Boolean(False)])) == Ok("\na\nnull\nfalse\n")
expect PrettyRecords.lines(Array([Object(Dict.empty())])) == Err(ExpectedScalars)
