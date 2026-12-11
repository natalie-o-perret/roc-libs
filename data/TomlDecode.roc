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
			_ = (if (bytes.get(pos + 1) == Ok('[')) Err(UnsupportedToml(pos)) else Ok({}))?
			(path, next) = TomlLex.key(bytes, TomlLex.horizontal(bytes, pos + 1), [], version)?
			_ = (if (path.len() < 128) Ok({}) else Err(TooDeep))?
			_ = (if (bytes.get(next) == Ok(']') and !declared.contains(path) and !dotted.contains(path) and !assigned.any(|parent| TomlTree.prefix(parent, path))) Ok({}) else Err(InvalidToml(pos)))?
			updated = TomlTree.put(fields, path, Object(Dict.empty()), True, pos)?
			after = line_end(bytes, next + 1)?
			document(bytes, after, updated, path, declared.append(path), assigned, dotted, version)
		}
		_ => {
			(keys, next) = TomlLex.key(bytes, pos, [], version)?
			path = section.concat(keys)
			_ = (if (path.len() <= 128) Ok({}) else Err(TooDeep))?
			_ = (if (bytes.get(next) == Ok('=') and !assigned.any(|parent| TomlTree.prefix(parent, path))) Ok({}) else Err(InvalidToml(pos)))?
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
