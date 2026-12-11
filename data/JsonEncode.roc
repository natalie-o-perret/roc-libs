## Stable object keys and exact decimal number tokens, without HTML escaping.
import DataValue
import JsonScalars
import JsonStrings

JsonEncode :: [].{
	write : DataValue -> Try(Str, [InvalidNumber(Str), TooDeep])
	write = |value| encode(value, 0)
}

encode : DataValue, U64 -> Try(Str, [InvalidNumber(Str), TooDeep])
encode = |value, depth| match value {
	Null => Ok("null")
	Boolean(flag) => Ok(if (flag) "true" else "false")
	String(text) => Ok(JsonStrings.quote(text))
	Number(token) => {
		bytes = Str.to_utf8(token)
		end = JsonScalars.number(bytes, 0) ? |_| InvalidNumber(token)
		if (end == bytes.len()) Ok(token) else Err(InvalidNumber(token))
	}
	Array(items) => {
		_ = check_depth(depth)?
		parts = items.map_try(|item| encode(item, depth + 1))?
		Ok("[${Str.join_with(parts, ",")}]")
	}
	Object(fields) => {
		_ = check_depth(depth)?
		parts = DataValue.entries(fields).map_try(
			|(key, item)| {
				encoded = encode(item, depth + 1)?
				Ok("${JsonStrings.quote(key)}:${encoded}")
			},
		)?
		Ok("{${Str.join_with(parts, ",")}}")
	}
}

check_depth : U64 -> Try({}, [TooDeep])
check_depth = |depth| if (depth < 128) Ok({}) else Err(TooDeep)
