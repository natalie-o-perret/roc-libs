import DataValue
import TomlLex

TomlTree :: [].{
	put : Dict(Str, DataValue), List(Str), DataValue, Bool, U64 -> Try(Dict(Str, DataValue), TomlLex.Err)
	put = |fields, path, value, header, pos| match path {
		[] => Err(InvalidToml(pos))
		[key] => match (fields.get(key), header) {
			(Err(_), _) => Ok(fields.insert(key, value))
			(Ok(Object(_)), True) => Ok(fields)
			_ => Err(InvalidToml(pos))
		}
		[key, .. as rest] => {
			child = match fields.get(key) {
				Err(_) => Dict.empty()
				Ok(Object(table)) => table
				_ => {
					return Err(InvalidToml(pos))
				}
			}
			updated = put(child, rest, value, header, pos)?
			Ok(fields.insert(key, Object(updated)))
		}
	}

	prefix : List(Str), List(Str) -> Bool
	prefix = |parent, path| parent.len() <= path.len() and path.take_first(parent.len()) == parent
}
