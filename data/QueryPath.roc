import QueryProgram
import JsonCodec

QueryPath :: [].{
	read : List(U8), List(QueryProgram), Bool -> Try({ steps : List(QueryProgram), projection : [None, Some(Str)] }, [InvalidQuery, TooDeep])
	read = |bytes, out, field| {
		if out.len() > 128 {
			return Err(TooDeep)
		}
		match bytes {
			[] => Ok({ steps: out, projection: None })
			['.', '.', ..] => Err(InvalidQuery)
			['.', .. as rest] if !rest.is_empty() => read(rest, out, True)
			['[', ']', .. as rest] => read(rest, out.append(Each), False)
			['[', .. as rest] => {
				(after_key, rest_after) = bracket(rest, [], False, False)?
				part = match JsonCodec.decode(after_key) {
					Ok(String(key)) => Field(key)
					_ => {
						digits = after_key.drop_prefix("-")
						if digits == "" or !digits.to_utf8().all(|b| b >= '0' and b <= '9') {
							return Err(InvalidQuery)
						}
						index = I64.from_str(after_key).map_err(|_| InvalidQuery)?
						Index(index)
					}
				}
				read(rest_after, out.append(part), False)
			}
			['{', ..] if field => Ok({ steps: out, projection: Some(Str.from_utf8_lossy(bytes)) })
			_ => {
				length = bytes.find_first_index(|byte| !identifier(byte)).ok_or(bytes.len())
				name = bytes.take_first(length)
				if !field or name.is_empty() {
					return Err(InvalidQuery)
				}
				read(bytes.drop_first(name.len()), out.append(Field(Str.from_utf8_lossy(name))), False)
			}
		}
	}
	identifier : U8 -> Bool
	identifier = |byte| (byte >= 'a' and byte <= 'z') or (byte >= 'A' and byte <= 'Z') or (byte >= '0' and byte <= '9') or "_$-".to_utf8().contains(byte) or byte >= 128
}

bracket : List(U8), List(U8), Bool, Bool -> Try((Str, List(U8)), [InvalidQuery])
bracket = |bytes, out, quote, escape| match bytes {
	[] => Err(InvalidQuery)
	[']', .. as rest] if !quote => Ok((Str.from_utf8_lossy(out).trim(), rest))
	[byte, .. as rest] => {
		if escape {
			return bracket(rest, out.append(byte), quote, False)
		}
		if byte == '\\' and quote {
			return bracket(rest, out.append(byte), quote, True)
		}
		bracket(rest, out.append(byte), if (byte == '"') !quote else quote, False)
	}
}
