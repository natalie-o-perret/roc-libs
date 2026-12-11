import TomlStrings

YamlLex :: [].{
	Version : [V1_1, V1_2]
	Err : [InvalidYaml(U64), UnsupportedYaml(U64), YamlVersionMismatch({ expected : Version, declared : Version }), UnsupportedYamlVersion(Str), TooDeep]
	FormatErr : [InvalidYaml(U64), UnsupportedYaml(U64), YamlVersionMismatch({ expected : Version, declared : Version }), UnsupportedYamlVersion(Str), TooDeep, InvalidNumber(Str)]
	Line : { indent : U64, text : Str, number : U64 }
	space : List(U8), U64 -> U64
	space = |bytes, pos| match bytes.get(pos) {
		Ok(' ') | Ok('\t') => space(bytes, pos + 1)
		_ => pos
	}
	trim : Str -> Str
	trim = |text| {
		bytes = Str.to_utf8(text)
		start = space(bytes, 0)
		end = trim_end(bytes, bytes.len())
		Str.from_utf8_lossy(bytes.sublist({ start, len: if (end > start) end - start else 0 }))
	}
	comment : Str -> Str
	comment = |text| {
		bytes = Str.to_utf8(text)
		end = scan(bytes, 0, 0, False, 0, False)
		trim(Str.from_utf8_lossy(bytes.take_first(end)))
	}
	pair : Str -> [Absent, Present((Str, Str))]
	pair = |text| {
		bytes = Str.to_utf8(text)
		pos = scan(bytes, 0, 0, False, 0, True)
		if (pos == bytes.len()) Absent else Present((trim(Str.from_utf8_lossy(bytes.take_first(pos))), trim(Str.from_utf8_lossy(bytes.drop_first(pos + 1)))))
	}
	dash : Str -> Bool
	dash = |text| text == "-" or text.starts_with("- ") or text.starts_with("-\t")
	quoted : List(U8), U64, U64 -> Try((Str, U64), Err)
	quoted = |bytes, pos, line| if (bytes.get(pos) == Ok('\'')) single(bytes, pos + 1, line, []) else TomlStrings.read(bytes, pos, V1_1).map_err(|_| UnsupportedYaml(line))
}

trim_end : List(U8), U64 -> U64
trim_end = |bytes, end| if (end == 0) 0 else match bytes.get(end - 1) {
	Ok(' ') | Ok('\t') => trim_end(bytes, end - 1)
	_ => end
}

scan : List(U8), U64, U8, Bool, U64, Bool -> U64
scan = |bytes, pos, quote, escaped, depth, colon| match bytes.get(pos) {
	Err(_) => pos
	Ok(_) if escaped => scan(bytes, pos + 1, quote, False, depth, colon)
	Ok('\\') if quote == '"' => scan(bytes, pos + 1, quote, True, depth, colon)
	Ok('\'') if quote == '\'' and bytes.get(pos + 1) == Ok('\'') => scan(bytes, pos + 2, quote, False, depth, colon)
	Ok(byte) if quote != 0 => scan(bytes, pos + 1, if (byte == quote) 0 else quote, False, depth, colon)
	Ok(byte) if byte == '"' or byte == '\'' => scan(bytes, pos + 1, byte, False, depth, colon)
	Ok('#') if !colon and (pos == 0 or bytes.get(pos - 1) == Ok(' ') or bytes.get(pos - 1) == Ok('\t')) => pos
	Ok('[') | Ok('{') => scan(bytes, pos + 1, 0, False, depth + 1, colon)
	Ok(']') | Ok('}') => scan(bytes, pos + 1, 0, False, if (depth > 0) depth - 1 else 0, colon)
	Ok(':') if colon and depth == 0 and (pos + 1 == bytes.len() or YamlLex.space(bytes, pos + 1) > pos + 1) => pos
	_ => scan(bytes, pos + 1, 0, False, depth, colon)
}

single : List(U8), U64, U64, List(U8) -> Try((Str, U64), YamlLex.Err)
single = |bytes, pos, line, out| match bytes.get(pos) {
	Ok('\'') if bytes.get(pos + 1) == Ok('\'') => single(bytes, pos + 2, line, out.append('\''))
	Ok('\'') => Ok((Str.from_utf8_lossy(out), pos + 1))
	Ok(byte) => single(bytes, pos + 1, line, out.append(byte))
	_ => Err(InvalidYaml(line))
}
