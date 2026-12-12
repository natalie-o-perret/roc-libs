## Single-line YAML quotes and escapes, without borrowing TOML's raw-character rules.
import UnicodeHex

YamlQuoted :: [].{
	Err : [InvalidYaml(U64), UnsupportedYaml(U64)]
	read : List(U8), U64, U64 -> Try((Str, U64), Err)
	read = |bytes, pos, line| {
		quote = bytes.get(pos) ? |_| InvalidYaml(line)
		collect(bytes, pos + 1, quote, line, [])
	}
}

collect : List(U8), U64, U8, U64, List(U8) -> Try((Str, U64), YamlQuoted.Err)
collect = |bytes, pos, quote, line, out| match bytes.get(pos) {
	Ok('\'') if quote == '\'' and bytes.get(pos + 1) == Ok('\'') => collect(bytes, pos + 2, quote, line, out.append('\''))
	Ok(byte) if byte == quote => Ok((Str.from_utf8_lossy(out), pos + 1))
	Ok('\\') if quote == '"' => {
		(value, next) = escape(bytes, pos + 1, line)?
		collect(bytes, next, quote, line, out.concat(Str.to_utf8(value)))
	}
	Ok('\n') | Ok('\r') | Err(_) => Err(UnsupportedYaml(line))
	Ok(byte) if byte < 32 and byte != '\t' => Err(InvalidYaml(line))
	Ok(byte) => collect(bytes, pos + 1, quote, line, out.append(byte))
}

escape : List(U8), U64, U64 -> Try((Str, U64), YamlQuoted.Err)
escape = |bytes, pos, line| {
	byte = bytes.get(pos) ? |_| UnsupportedYaml(line)
	match byte {
		'x' | 'u' | 'U' => {
			count = match byte {
				'x' => 2
				'u' => 4
				_ => 8
			}
			digits = bytes.sublist({ start: pos + 1, len: count })
			if digits.len() != count {
				return Err(InvalidYaml(line))
			}
			text = UnicodeHex.read(digits) ? |_| InvalidYaml(line)
			Ok((text, pos + 1 + count))
		}
		_ => {
			code : U32
			code = match byte {
				'0' => 0
				'a' => 7
				'b' => 8
				't' | '\t' => 9
				'n' => 10
				'v' => 11
				'f' => 12
				'r' => 13
				'e' => 27
				' ' => 32
				'"' => 34
				'/' => 47
				'\\' => 92
				'N' => 0x85
				'_' => 0xA0
				'L' => 0x2028
				'P' => 0x2029
				_ => {
					return Err(InvalidYaml(line))
				}
			}
			text = Str.from_utf32_be([24, 16, 8, 0].map(|shift| code.shr_zf_wrap(shift).to_u8_wrap())) ? |_| InvalidYaml(line)
			Ok((text, pos + 1))
		}
	}
}

expect YamlQuoted.read(Str.to_utf8("\"\\b\\t\\n\\f\\r\\\"\\\\\""), 0, 1).map_ok(|(text, _)| text) == Ok("\u(0008)\t\n\u(000c)\r\"\\")
expect YamlQuoted.read(Str.to_utf8("'it''s literal \\n'"), 0, 1).map_ok(|(text, _)| text) == Ok("it's literal \\n")
expect YamlQuoted.read(Str.to_utf8("\"\\x\""), 0, 5) == Err(InvalidYaml(5))
expect YamlQuoted.read(Str.to_utf8("\"\\u00e9\\U0001F600\""), 0, 1).map_ok(|(text, _)| text) == Ok("é😀")
