import XmlNode
import XmlChars
import XmlLex

XmlText :: [].{
	read : List(U8), U64, U8, List(U8) -> Try((Str, U64), XmlNode.Err)
	read = |bytes, pos, stop, out| match bytes.get(pos) {
		Err(_) => if (stop == '<') Ok((Str.from_utf8_lossy(out), pos)) else Err(InvalidXml(pos))
		Ok(byte) if byte == stop => Ok((Str.from_utf8_lossy(out), pos))
		Ok('&') => {
			(value, next) = entity(bytes, pos)?
			read(bytes, next, stop, out.concat(Str.to_utf8(value)))
		}
		Ok('<') => Err(InvalidXml(pos))
		Ok(']') if stop == '<' and XmlLex.starts(bytes, pos, "]]>") => Err(InvalidXml(pos))
		Ok(byte) => read(bytes, pos + 1, stop, out.append(if (stop != '<' and (byte == '\t' or byte == '\n' or byte == '\r')) ' ' else byte))
	}

	escape : Str, Bool -> Str
	escape = |text, attribute| Str.from_utf8_lossy(
		Str.to_utf8(text).fold(
			[],
			|out, byte| {
				encoded = match byte {
					'&' => "&amp;"
					'<' => "&lt;"
					'>' => "&gt;"
					'"' if attribute => "&quot;"
					'\r' => "&#13;"
					'\n' if attribute => "&#10;"
					'\t' if attribute => "&#9;"
					_ => {
						return out.append(byte)
					}
				}
				out.concat(Str.to_utf8(encoded))
			},
		),
	)
}

entity : List(U8), U64 -> Try((Str, U64), XmlNode.Err)
entity = |bytes, pos| {
	end = XmlLex.until(bytes, pos + 1, ";")?
	token = Str.from_utf8_lossy(bytes.sublist({ start: pos + 1, len: end - pos - 1 }))
	value = match token {
		"amp" => Ok("&")
		"lt" => Ok("<")
		"gt" => Ok(">")
		"quot" => Ok("\"")
		"apos" => Ok("'")
		_ if token.starts_with("#") => numeric(Str.to_utf8(token).drop_first(1), pos)
		_ => Err(UnsupportedXml(pos))
	}?
	Ok((value, end + 1))
}

numeric : List(U8), U64 -> Try(Str, XmlNode.Err)
numeric = |token, pos| {
	(radix, digits) = match token {
		['x', .. as rest] => (16.U32, rest)
		_ => (10, token)
	}
	_ = (if (!digits.is_empty()) Ok({}) else Err(InvalidXml(pos)))?
	code = digits.fold_try(
		0.U32,
		|acc, byte| {
			value = match byte {
				_ if byte >= '0' and byte <= '9' => Ok(byte - '0')
				_ if radix == 16 and byte >= 'a' and byte <= 'f' => Ok(byte - 'a' + 10)
				_ if radix == 16 and byte >= 'A' and byte <= 'F' => Ok(byte - 'A' + 10)
				_ => Err(InvalidXml(pos))
			}?
			if (acc > (0x10FFFF - value.to_u32()) // radix) Err(InvalidXml(pos)) else Ok(acc * radix + value.to_u32())
		},
	)?
	_ = (if (XmlChars.valid(code)) Ok({}) else Err(InvalidXml(pos)))?
	Str.from_utf32_be([24, 16, 8, 0].map(|shift| code.shr_zf_wrap(shift).to_u8_wrap())).map_err(|_| InvalidXml(pos))
}
