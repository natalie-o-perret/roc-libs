## Only value-following commas can be trailing commas, not `[,]` or `{,}`.
JsonCComma :: [].{
	strip : List(U8) -> List(U8)
	strip = |bytes| read(bytes, False, False, 0, [])
}

read = |bytes, quoted, escaped, previous, out| match bytes {
	[] => out
	[byte, .. as rest] => {
		if escaped {
			return read(rest, quoted, False, previous, out.append(byte))
		}
		if quoted and byte == '\\' {
			return read(rest, True, True, previous, out.append(byte))
		}
		if byte == '"' {
			return read(rest, !quoted, False, '"', out.append(byte))
		}
		if quoted {
			return read(rest, True, False, previous, out.append(byte))
		}
		trailing = if byte == ',' and ![0, '[', '{', ':', ','].contains(previous) {
			match skip_space(rest).first() {
				Ok(']') | Ok('}') => True
				_ => False
			}
		} else False
		last = if (space(byte)) previous else byte
		read(rest, False, False, last, out.append(if (trailing) ' ' else byte))
	}
}

skip_space = |bytes| match bytes {
	[byte, .. as rest] if space(byte) => skip_space(rest)
	_ => bytes
}

space = |byte| byte == ' ' or byte == '\t' or byte == '\r' or byte == '\n'
