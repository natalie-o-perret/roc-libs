import DataValue
import TomlLex
import TomlNumber
import TomlStrings

TomlValues :: [].{
	read : List(U8), U64, U64, TomlLex.Version -> Try((DataValue, U64), TomlLex.Err)
	read = |bytes, pos, depth, version| match bytes.get(pos) {
		Ok('"') | Ok('\'') => TomlStrings.read(bytes, pos, version).map_ok(|(text, next)| (String(text), next))
		Ok('[') if depth < 128 => array(bytes, TomlLex.skip(bytes, pos + 1)?, depth + 1, version, [])
		Ok('{') if depth < 128 => table(bytes, table_space(bytes, pos + 1, version)?, depth + 1, version, Dict.empty())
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

table : List(U8), U64, U64, TomlLex.Version, Dict(Str, DataValue) -> Try((DataValue, U64), TomlLex.Err)
table = |bytes, pos, depth, version, out| match bytes.get(pos) {
	Ok('}') => Ok((Object(out), pos + 1))
	_ => {
		(keys, after_key) = TomlLex.key(bytes, pos, [], version)?
		name = match keys {
			[single] => single
			_ => {
				return Err(UnsupportedToml(pos))
			}
		}
		_ = (if (out.contains(name) or bytes.get(after_key) != Ok('=')) Err(InvalidToml(after_key)) else Ok({}))?
		(value, next) = TomlValues.read(bytes, TomlLex.horizontal(bytes, after_key + 1), depth, version)?
		after = table_space(bytes, next, version)?
		match bytes.get(after) {
			Ok(',') => {
				following = table_space(bytes, after + 1, version)?
				_ = (if (version == V1_0 and bytes.get(following) == Ok('}')) Err(InvalidToml(following)) else Ok({}))?
				table(bytes, following, depth, version, out.insert(name, value))
			}
			Ok('}') => Ok((Object(out.insert(name, value)), after + 1))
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
