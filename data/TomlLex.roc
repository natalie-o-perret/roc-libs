## TOML byte positions, whitespace, keys and single-line strings.
import JsonStrings
import TomlStrings

TomlLex :: [].{
	Version : TomlStrings.Version
	Err : TomlStrings.Err
	quoted : Str -> Str
	quoted = |text| {
		bytes = Str.to_utf8(JsonStrings.quote(text))
		escaped = bytes.fold(
			[],
			|out, byte| match byte {
				127 => out.concat(Str.to_utf8("\\u007f"))
				_ => out.append(byte)
			},
		)
		Str.from_utf8_lossy(escaped)
	}
	horizontal : List(U8), U64 -> U64
	horizontal = |bytes, pos| match bytes.get(pos) {
		Ok(' ') | Ok('\t') => horizontal(bytes, pos + 1)
		_ => pos
	}

	skip : List(U8), U64 -> Try(U64, Err)
	skip = |bytes, pos| match bytes.get(pos) {
		Ok(' ') | Ok('\t') | Ok('\n') => skip(bytes, pos + 1)
		Ok('\r') if bytes.get(pos + 1) == Ok('\n') => skip(bytes, pos + 2)
		Ok('#') => comment(bytes, pos + 1)
		_ => Ok(pos)
	}

	key : List(U8), U64, List(Str), Version -> Try((List(Str), U64), Err)
	key = |bytes, pos, parts, version| {
		if parts.len() >= 128 {
			return Err(TooDeep)
		}
		(name, next) = match bytes.get(pos) {
			Ok('"') | Ok('\'') => TomlStrings.read(bytes, pos, version)
			_ => {
				end = bare_end(bytes, pos)
				if end == pos {
					return Err(InvalidToml(pos))
				}
				bare = Str.from_utf8_lossy(bytes.sublist({ start: pos, len: end - pos }))
				Ok((bare, end))
			}
		}?
		after = horizontal(bytes, next)
		updated = parts.append(name)
		if bytes.get(after) == Ok('.') {
			return key(bytes, horizontal(bytes, after + 1), updated, version)
		}
		Ok((updated, after))
	}

	string : List(U8), U64 -> Try((Str, U64), Err)
	string = |bytes, pos| TomlStrings.read(bytes, pos, V1_0)
}

comment : List(U8), U64 -> Try(U64, TomlLex.Err)
comment = |bytes, pos| match bytes.get(pos) {
	Err(_) | Ok('\n') | Ok('\r') => TomlLex.skip(bytes, pos)
	Ok(byte) if (byte < 32 and byte != '\t') or byte == 127 => Err(InvalidToml(pos))
	_ => comment(bytes, pos + 1)
}

bare_end : List(U8), U64 -> U64
bare_end = |bytes, pos| match bytes.get(pos) {
	Ok(byte) if (byte >= 'a' and byte <= 'z')
		or (byte >= 'A' and byte <= 'Z')
		or (byte >= '0' and byte <= '9')
		or byte == '_' or byte == '-' => bare_end(bytes, pos + 1)
	_ => pos
}
