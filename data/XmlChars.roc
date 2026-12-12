import XmlNode

XmlChars :: [].{
	valid : U32, XmlNode.Version -> Bool
	valid = |code, version| code == 9
		or code == 10
		or code == 13
		or (code >= (if (version == V1_1) 1 else 32) and code <= 0xD7FF)
		or (code >= 0xE000 and code <= 0xFFFD)
		or (code >= 0x10000 and code <= 0x10FFFF)

	restricted : U32 -> Bool
	restricted = |code| [(1, 8), (11, 12), (14, 31), (127, 132), (134, 159)].any(|(low, high)| code >= low and code <= high)

	point : List(U8), U64 -> Try((U32, U64), XmlNode.Err)
	point = |bytes, pos| {
		first = bytes.get(pos) ? |_| InvalidXml(pos)
		(count, mask) = match first {
			value if value < 128 => (1, 127)
			value if value < 224 => (2, 31)
			value if value < 240 => (3, 15)
			_ => (4, 7)
		}
		code = bytes.sublist({ start: pos + 1, len: count - 1 }).fold(
			first.bitwise_and(mask).to_u32(),
			|acc, byte| acc.shl_wrap(6).bitwise_or(byte.bitwise_and(63).to_u32()),
		)
		Ok((code, pos + count))
	}

	name_start : U32 -> Bool
	name_start = |code| code == ':' or code == '_' or [
		(65, 90),
		(97, 122),
		(0xC0, 0xD6),
		(0xD8, 0xF6),
		(0xF8, 0x2FF),
		(0x370, 0x37D),
		(0x37F, 0x1FFF),
		(0x200C, 0x200D),
		(0x2070, 0x218F),
		(0x2C00, 0x2FEF),
		(0x3001, 0xD7FF),
		(0xF900, 0xFDCF),
		(0xFDF0, 0xFFFD),
		(0x10000, 0xEFFFF),
	].any(|(low, high)| code >= low and code <= high)

	name_char : U32 -> Bool
	name_char = |code| name_start(code)
		or code == '-'
		or code == '.'
		or code == 0xB7
		or (code >= '0' and code <= '9')
		or (code >= 0x300 and code <= 0x36F)
		or (code >= 0x203F and code <= 0x2040)

	check : List(U8), U64, XmlNode.Version, Bool -> Try({}, XmlNode.Err)
	check = |bytes, pos, version, literal| if (pos >= bytes.len()) Ok({}) else {
		(code, next) = point(bytes, pos)?
		if (valid(code, version) and !(literal and version == V1_1 and restricted(code))) check(bytes, next, version, literal) else Err(InvalidXml(pos))
	}

	whitespace : Str -> Bool
	whitespace = |text| Str.to_utf8(text).all(|byte| byte == ' ' or byte == '\t' or byte == '\n' or byte == '\r')
}
