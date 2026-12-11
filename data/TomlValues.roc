import DataValue
import TomlLex
import TomlNumber

TomlValues :: [].{
	read : List(U8), U64, U64 -> Try((DataValue, U64), TomlLex.Err)
	read = |bytes, pos, depth| match bytes.get(pos) {
		Ok('"') | Ok('\'') => TomlLex.string(bytes, pos).map_ok(|(text, next)| (String(text), next))
		Ok('[') if depth < 128 => array(bytes, TomlLex.skip(bytes, pos + 1)?, depth + 1, [])
		Ok('{') if depth < 128 => table(bytes, TomlLex.horizontal(bytes, pos + 1), depth + 1, Dict.empty())
		Ok('[') | Ok('{') => Err(InvalidToml(pos))
		_ => {
			next = atom_end(bytes, pos)
			token = Str.from_utf8_lossy(bytes.sublist({ start: pos, len: next - pos }))
			value = TomlNumber.read(token, pos)?
			Ok((value, next))
		}
	}
}

array : List(U8), U64, U64, List(DataValue) -> Try((DataValue, U64), TomlLex.Err)
array = |bytes, pos, depth, out| match bytes.get(pos) {
	Ok(']') => Ok((Array(out), pos + 1))
	_ => {
		(value, next) = TomlValues.read(bytes, pos, depth)?
		after = TomlLex.skip(bytes, next)?
		match bytes.get(after) {
			Ok(',') => array(bytes, TomlLex.skip(bytes, after + 1)?, depth, out.append(value))
			Ok(']') => Ok((Array(out.append(value)), after + 1))
			_ => Err(InvalidToml(after))
		}
	}
}

table : List(U8), U64, U64, Dict(Str, DataValue) -> Try((DataValue, U64), TomlLex.Err)
table = |bytes, pos, depth, out| match bytes.get(pos) {
	Ok('}') => Ok((Object(out), pos + 1))
	_ => {
		(keys, after_key) = TomlLex.key(bytes, pos, [])?
		name = match keys {
			[single] => single
			_ => {
				return Err(UnsupportedToml(pos))
			}
		}
		_ = (if (out.contains(name) or bytes.get(after_key) != Ok('=')) Err(InvalidToml(after_key)) else Ok({}))?
		(value, next) = TomlValues.read(bytes, TomlLex.horizontal(bytes, after_key + 1), depth)?
		after = TomlLex.horizontal(bytes, next)
		match bytes.get(after) {
			Ok(',') if bytes.get(TomlLex.horizontal(bytes, after + 1)) != Ok('}') => table(bytes, TomlLex.horizontal(bytes, after + 1), depth, out.insert(name, value))
			Ok('}') => Ok((Object(out.insert(name, value)), after + 1))
			_ => Err(InvalidToml(after))
		}
	}
}

atom_end : List(U8), U64 -> U64
atom_end = |bytes, pos| match bytes.get(pos) {
	Err(_) | Ok(' ') | Ok('\t') | Ok('\r') | Ok('\n') | Ok('#') | Ok(',') | Ok(']') | Ok('}') => pos
	_ => atom_end(bytes, pos + 1)
}
