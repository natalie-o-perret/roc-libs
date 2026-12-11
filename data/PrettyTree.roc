## Sorted object fields and indexed arrays, rendered without output effects.
import DataValue
import JsonCodec
import JsonStrings
import PrettyText

PrettyTree :: [].{
	render : DataValue -> Try(Str, [InvalidNumber(Str), TooDeep])
	render = |value| {
		entries = children(value)
		if (entries.is_empty())
			JsonCodec.encode(value).map_ok(|text| PrettyText.clean(text).concat("\n"))
		else
			draw(entries, "", 1)
	}
}

children : DataValue -> List((Str, DataValue))
children = |value| match value {
	Object(fields) => DataValue.entries(fields).map(|(key, item)| (PrettyText.clean(JsonStrings.quote(key)), item))
	Array(items) => items.map_with_index(|item, index| ("[${index.to_str()}]", item))
	_ => []
}

draw : List((Str, DataValue)), Str, U64 -> Try(Str, [InvalidNumber(Str), TooDeep])
draw = |entries, prefix, depth| {
	lines = entries.map_with_index(|entry, index| (entry, index + 1 == entries.len())).map_try(
		|((label, value), last)| node(value, label, prefix, last, depth),
	)?
	Ok(Str.join_with(lines, ""))
}

node : DataValue, Str, Str, Bool, U64 -> Try(Str, [InvalidNumber(Str), TooDeep])
node = |value, label, prefix, last, depth| {
	_ = match (value, depth < 128) {
		(Array(_), False) | (Object(_), False) => Err(TooDeep)
		_ => Ok({})
	}?
	head = "${prefix}${if (last) "└── " else "├── "}${label}"
	entries = children(value)
	if entries.is_empty() {
		text = JsonCodec.encode(value)?
		Ok("${head}: ${PrettyText.clean(text)}\n")
	} else {
		nested = draw(entries, prefix.concat(if (last) "    " else "│   "), depth + 1)?
		Ok("${head}\n${nested}")
	}
}

expect PrettyTree.render(Object(Dict.from_list([("b", Number("2")), ("a", Number("1"))]))) == Ok("├── \"a\": 1\n└── \"b\": 2\n")
expect {
	nested = Object(Dict.from_list([("y", Null)]))
	PrettyTree.render(Object(Dict.from_list([("x", nested)]))) == Ok("└── \"x\"\n    └── \"y\": null\n")
}
expect PrettyTree.render(Array([String("x"), Array([])])) == Ok("├── [0]: \"x\"\n└── [1]: []\n")
expect [Null, Array([]), Object(Dict.empty())].map(PrettyTree.render) == [Ok("null\n"), Ok("[]\n"), Ok("{}\n")]
expect PrettyTree.render(Number("NaN")) == Err(InvalidNumber("NaN"))
expect PrettyTree.render(List.repeat(0, 129).fold(Null, |value, _| Array([value]))) == Err(TooDeep)
expect PrettyTree.render(List.repeat(0, 128).fold(Null, |value, _| Array([value]))).is_ok()
expect PrettyTree.render(Object(Dict.from_list([("x", Number("NaN"))]))) == Err(InvalidNumber("NaN"))
