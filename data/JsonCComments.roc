## Replace comments with whitespace so strict-parser offsets stay meaningful.
JsonCComments :: [].{
	strip : List(U8) -> Try(List(U8), [InvalidJsonC(U64)])
	strip = |bytes| read(bytes, 0, False, False, [])
}

read : List(U8), U64, Bool, Bool, List(U8) -> Try(List(U8), [InvalidJsonC(U64)])
read = |bytes, pos, quoted, escaped, out| match bytes {
	[] if quoted => Err(InvalidJsonC(pos))
	[] => Ok(out)
	['/', '/', .. as rest] if !quoted => {
		(next, end, padded) = line(rest, pos + 2, out.concat([' ', ' ']))
		read(next, end, False, False, padded)
	}
	['/', '*', .. as rest] if !quoted => {
		(next, end, padded) = block(rest, pos + 2, out.concat([' ', ' ']))?
		read(next, end, False, False, padded)
	}
	[byte, .. as rest] => {
		if escaped {
			return read(rest, pos + 1, quoted, False, out.append(byte))
		}
		if quoted and byte == '\\' {
			return read(rest, pos + 1, True, True, out.append(byte))
		}
		read(rest, pos + 1, if (byte == '"') !quoted else quoted, False, out.append(byte))
	}
}

line : List(U8), U64, List(U8) -> (List(U8), U64, List(U8))
line = |bytes, pos, out| match bytes {
	[] | ['\n', ..] | ['\r', ..] => (bytes, pos, out)
	[_, .. as rest] => line(rest, pos + 1, out.append(' '))
}

block : List(U8), U64, List(U8) -> Try((List(U8), U64, List(U8)), [InvalidJsonC(U64)])
block = |bytes, pos, out| match bytes {
	[] => Err(InvalidJsonC(pos))
	['*', '/', .. as rest] => Ok((rest, pos + 2, out.concat([' ', ' '])))
	[byte, .. as rest] => block(rest, pos + 1, out.append(if (byte == '\n' or byte == '\r') byte else ' '))
}
