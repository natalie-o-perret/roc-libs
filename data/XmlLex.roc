import XmlNode
import XmlChars

XmlLex :: [].{
	starts : List(U8), U64, Str -> Bool
	starts = |bytes, pos, token| bytes.sublist({ start: pos, len: Str.count_utf8_bytes(token) }) == Str.to_utf8(token)

	space : List(U8), U64 -> U64
	space = |bytes, pos| match bytes.get(pos) {
		Ok(' ') | Ok('\t') | Ok('\r') | Ok('\n') => space(bytes, pos + 1)
		_ => pos
	}

	name : List(U8), U64 -> Try((Str, U64), XmlNode.Err)
	name = |bytes, pos| {
		(code, next) = XmlChars.point(bytes, pos)?
		if !XmlChars.name_start(code) {
			return Err(InvalidXml(pos))
		}
		end = name_end(bytes, next)
		Ok((Str.from_utf8_lossy(bytes.sublist({ start: pos, len: end - pos })), end))
	}

	until : List(U8), U64, Str -> Try(U64, XmlNode.Err)
	until = |bytes, pos, token| {
		if starts(bytes, pos, token) {
			return Ok(pos)
		}
		if pos >= bytes.len() {
			return Err(InvalidXml(pos))
		}
		until(bytes, pos + 1, token)
	}

	reserved : Str -> Bool
	reserved = |target| Str.to_utf8(target).map(|byte| if (byte >= 'A' and byte <= 'Z') byte + 32 else byte) == ['x', 'm', 'l']

	normalise : List(U8), XmlNode.Version -> List(U8)
	normalise = |bytes, version| normalised(bytes, version, [])
}

name_end : List(U8), U64 -> U64
name_end = |bytes, pos| match XmlChars.point(bytes, pos) {
	Ok((code, next)) if XmlChars.name_char(code) => name_end(bytes, next)
	_ => pos
}

normalised : List(U8), XmlNode.Version, List(U8) -> List(U8)
normalised = |bytes, version, out| match bytes {
	[] => out
	['\r', '\n', .. as rest] => normalised(rest, version, out.append('\n'))
	['\r', 0xC2, 0x85, .. as rest] if version == V1_1 => normalised(rest, version, out.append('\n'))
	[0xC2, 0x85, .. as rest] if version == V1_1 => normalised(rest, version, out.append('\n'))
	[0xE2, 0x80, 0xA8, .. as rest] if version == V1_1 => normalised(rest, version, out.append('\n'))
	['\r', .. as rest] => normalised(rest, version, out.append('\n'))
	[byte, .. as rest] => normalised(rest, version, out.append(byte))
}
