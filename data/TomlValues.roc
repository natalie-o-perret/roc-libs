import DataValue
import TomlLex
import TomlNumber
import TomlStrings
import TomlTree

TomlValues :: [].{
	read : List(U8), U64, U64, TomlLex.Version -> Try((DataValue, U64), TomlLex.Err)
	read = |bytes, pos, depth, version| match bytes.get(pos) {
		Ok('"') | Ok('\'') => TomlStrings.read(bytes, pos, version).map_ok(|(text, next)| (String(text), next))
		Ok('[') if depth < 128 => array(bytes, TomlLex.skip(bytes, pos + 1)?, depth + 1, version, [])
		Ok('{') if depth < 128 => table(bytes, table_space(bytes, pos + 1, version)?, depth + 1, version, Dict.empty(), [])
		Ok('[') | Ok('{') => Err(TooDeep)
		_ => {
			next = atom_end(bytes, pos)
			token = Str.from_utf8_lossy(bytes.sublist({ start: pos, len: next - pos }))
			value = TomlNumber.read(token, pos)?
			Ok((value, next))
		}
	}
}

array : List(U8), U64, U64, TomlLex.Version, List(DataValue) -> Try((DataValue, U64), TomlLex.Err)
array = |bytes, pos, depth, version, out| match bytes.get(pos) {
	Ok(']') => Ok((Array(out), pos + 1))
	_ => {
		(value, next) = TomlValues.read(bytes, pos, depth, version)?
		after = TomlLex.skip(bytes, next)?
		match bytes.get(after) {
			Ok(',') => array(bytes, TomlLex.skip(bytes, after + 1)?, depth, version, out.append(value))
			Ok(']') => Ok((Array(out.append(value)), after + 1))
			_ => Err(InvalidToml(after))
		}
	}
}

table : List(U8), U64, U64, TomlLex.Version, Dict(Str, DataValue), List(List(Str)) -> Try((DataValue, U64), TomlLex.Err)
table = |bytes, pos, depth, version, out, assigned| match bytes.get(pos) {
	Ok('}') => Ok((Object(out), pos + 1))
	_ => {
		(keys, after_key) = TomlLex.key(bytes, pos, [], version)?
		value_depth = depth + keys.len() - 1
		_ = (if (value_depth <= 128) Ok({}) else Err(TooDeep))?
		_ = (if (assigned.any(|parent| TomlTree.prefix(parent, keys)) or bytes.get(after_key) != Ok('=')) Err(InvalidToml(after_key)) else Ok({}))?
		(value, next) = TomlValues.read(bytes, TomlLex.horizontal(bytes, after_key + 1), value_depth, version)?
		updated = TomlTree.put(out, keys, value, False, pos)?
		after = table_space(bytes, next, version)?
		match bytes.get(after) {
			Ok(',') => {
				following = table_space(bytes, after + 1, version)?
				_ = (if (version == V1_0 and bytes.get(following) == Ok('}')) Err(InvalidToml(following)) else Ok({}))?
				table(bytes, following, depth, version, updated, assigned.append(keys))
			}
			Ok('}') => Ok((Object(updated), after + 1))
			_ => Err(InvalidToml(after))
		}
	}
}

table_space : List(U8), U64, TomlLex.Version -> Try(U64, TomlLex.Err)
table_space = |bytes, pos, version| if (version == V1_1) TomlLex.skip(bytes, pos) else Ok(TomlLex.horizontal(bytes, pos))

atom_end : List(U8), U64 -> U64
atom_end = |bytes, pos| match bytes.get(pos) {
	Err(_) | Ok(' ') | Ok('\t') | Ok('\r') | Ok('\n') | Ok('#') | Ok(',') | Ok(']') | Ok('}') => pos
	_ => atom_end(bytes, pos + 1)
}

expect [V1_0, V1_1].all(
	|version| ["{a.b=1,a.b=2}", "{a.b=1,'a'.\"b\"=2}", "{a=1,a.b=2}", "{a.b=1,a=2}", "{a={},a.b=2}", "{a.b={},a.b.c=2}", "{a.b=1,a={c=2}}", "{a.b=1,a.b.c=2}"].all(
		|text| match TomlValues.read(Str.to_utf8(text), 0, 1, version) {
			Err(InvalidToml(_)) => True
			_ => False
		},
	),
)
expect [V1_0, V1_1].all(
	|version| ["{a..b=1}", "{.a=1}", "{a.=1}", "{a.\nb=1}", "{a.b 1}", "{a.b=1 c=2}"].all(
		|text| match TomlValues.read(Str.to_utf8(text), 0, 1, version) {
			Err(InvalidToml(_)) => True
			_ => False
		},
	),
)
