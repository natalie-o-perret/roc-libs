import DataValue
import TomlLex
import TomlNumber

TomlEncode :: [].{
	write : DataValue -> Try(Str, [InvalidTomlValue, TooDeep])
	write = |value| match value {
		Object(fields) => {
			lines = DataValue.entries(fields).map_try(
				|(key, item)| {
					encoded = inline(item, 1)?
					Ok("${TomlLex.quoted(key)} = ${encoded}")
				},
			)?
			Ok(Str.join_with(lines, "\n").concat("\n"))
		}
		_ => Err(InvalidTomlValue)
	}
}

inline : DataValue, U64 -> Try(Str, [InvalidTomlValue, TooDeep])
inline = |value, depth| match value {
	Null => Err(InvalidTomlValue)
	Boolean(flag) => Ok(if (flag) "true" else "false")
	String(text) => Ok(TomlLex.quoted(text))
	Number(token) => {
		decoded = TomlNumber.read(token, 0) ? |_| InvalidTomlValue
		if (decoded == Number(token)) Ok(token) else Err(InvalidTomlValue)
	}
	Array(items) if depth < 128 => items.map_try(|item| inline(item, depth + 1)).map_ok(|parts| "[${Str.join_with(parts, ", ")}]")
	Object(fields) if depth < 128 => DataValue.entries(fields).map_try(
		|(key, item)| {
			encoded = inline(item, depth + 1)?
			Ok("${TomlLex.quoted(key)} = ${encoded}")
		},
	).map_ok(|parts| "{${Str.join_with(parts, ", ")}}")
	_ => Err(TooDeep)
}
