import DataValue
import JsonCodec

PrettyGron :: [].{
	render : DataValue -> Try(Str, [InvalidNumber(Str), TooDeep])
	render = |value| read(value, "json", 0, []).map_ok(|lines| Str.join_with(lines, ""))
}

read : DataValue, Str, U64, List(Str) -> Try(List(Str), [InvalidNumber(Str), TooDeep])
read = |value, path, depth, lines| {
	if depth > 128 {
		return Err(TooDeep)
	}
	match value {
		Object(fields) => DataValue.entries(fields).fold_try(
			lines.append("${path} = {};\n"),
			|out, (key, child)| {
				part = if (identifier(key)) ".${key}" else "[${Json.to_str(key)}]"
				read(child, path.concat(part), depth + 1, out)
			},
		)
		Array(items) => items.map_with_index(|child, index| (child, index)).fold_try(
			lines.append("${path} = [];\n"),
			|out, (child, index)| {
				read(child, "${path}[${index.to_str()}]", depth + 1, out)
			},
		)
		_ => JsonCodec.encode(value).map_ok(|text| lines.append("${path} = ${text};\n"))
	}
}

identifier = |key| {
	bytes = key.to_utf8()
	first = bytes.first().ok_or(0)
	valid_first = (first >= 'a' and first <= 'z') or (first >= 'A' and first <= 'Z') or first == '_' or first == '$'
	valid_first and bytes.all(|b| (b >= 'a' and b <= 'z') or (b >= 'A' and b <= 'Z') or (b >= '0' and b <= '9') or b == '_' or b == '$')
}

expect PrettyGron.render(Object(Dict.from_list([("a.b", Array([Number("9007199254740993")]))]))) == Ok("json = {};\njson[\"a.b\"] = [];\njson[\"a.b\"][0] = 9007199254740993;\n")
expect PrettyGron.render(Null) == Ok("json = null;\n")
