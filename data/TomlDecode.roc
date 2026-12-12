import DataValue
import TomlLex
import TomlValues
import TomlTree

TomlDecode :: [].{
	read : Str -> Try(DataValue, TomlLex.Err)
	read = |text| read_version(text, V1_0)
	read_version : Str, TomlLex.Version -> Try(DataValue, TomlLex.Err)
	read_version = |text, version| document(Str.to_utf8(text), 0, Dict.empty(), [], [], [], [], version).map_ok(|fields| Object(fields))
}

document : List(U8), U64, Dict(Str, DataValue), List(Str), List(List(Str)), List(List(Str)), List(List(Str)), TomlLex.Version -> Try(Dict(Str, DataValue), TomlLex.Err)
document = |bytes, start, fields, section, declared, assigned, dotted, version| {
	pos = TomlLex.skip(bytes, start)?
	match bytes.get(pos) {
		Err(_) => Ok(fields)
		Ok('[') => {
			if bytes.get(pos + 1) == Ok('[') {
				return Err(UnsupportedToml(pos))
			}
			(path, next) = TomlLex.key(bytes, TomlLex.horizontal(bytes, pos + 1), [], version)?
			if path.len() >= 128 {
				return Err(TooDeep)
			}
			if bytes.get(next) != Ok(']') or declared.contains(path) or dotted.contains(path) {
				return Err(InvalidToml(pos))
			}
			if assigned.any(|parent| TomlTree.prefix(parent, path)) {
				return Err(InvalidToml(pos))
			}
			updated = TomlTree.put(fields, path, Object(Dict.empty()), True, pos)?
			after = line_end(bytes, next + 1)?
			document(bytes, after, updated, path, declared.append(path), assigned, dotted, version)
		}
		_ => {
			(keys, next) = TomlLex.key(bytes, pos, [], version)?
			path = section.concat(keys)
			if path.len() > 128 {
				return Err(TooDeep)
			}
			if bytes.get(next) != Ok('=') or assigned.any(|parent| TomlTree.prefix(parent, path)) {
				return Err(InvalidToml(pos))
			}
			(value, after_value) = TomlValues.read(bytes, TomlLex.horizontal(bytes, next + 1), path.len(), version)?
			updated = TomlTree.put(fields, path, value, False, pos)?
			after = line_end(bytes, after_value)?
			implicit = keys.drop_last(1).map_with_index(|_, index| section.concat(keys.take_first(index + 1)))
			document(bytes, after, updated, section, declared, assigned.append(path), dotted.concat(implicit), version)
		}
	}
}

line_end : List(U8), U64 -> Try(U64, TomlLex.Err)
line_end = |bytes, pos| {
	after = TomlLex.horizontal(bytes, pos)
	match bytes.get(after) {
		Err(_) | Ok('\n') | Ok('#') => Ok(after)
		Ok('\r') if bytes.get(after + 1) == Ok('\n') => Ok(after)
		_ => Err(InvalidToml(after))
	}
}
