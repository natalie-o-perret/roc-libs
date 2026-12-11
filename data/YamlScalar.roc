import DataValue
import YamlLex
import YamlNumber

YamlScalar :: [].{
	plain : Str, U64 -> Try(DataValue, YamlLex.Err)
	plain = |text, line| {
		bytes = Str.to_utf8(text)
		first = match bytes {
			[byte, ..] => byte
			_ => 0
		}
		reserved = ['!', '&', '*', '|', '>', '@', '%', '`', '[', ']', '{', '}', ',', '#', '"', '\''].contains(first)
		ambiguous = (first == '-' or first == '?' or first == ':') and (bytes.len() == 1 or YamlLex.space(bytes, 1) > 1)
		_ = (if (reserved or ambiguous or bytes.any(|byte| ['"', '\'', '[', ']', '{', '}'].contains(byte)) or text.contains(": ") or text.contains(":\t") or text.ends_with(":")) Err(UnsupportedYaml(line)) else Ok({}))?
		match text {
			"" | "~" | "null" | "Null" | "NULL" => Ok(Null)
			"true" | "True" | "TRUE" => Ok(Boolean(True))
			"false" | "False" | "FALSE" => Ok(Boolean(False))
			".inf" | ".Inf" | ".INF" | "+.inf" | "+.Inf" | "+.INF" | "-.inf" | "-.Inf" | "-.INF" | ".nan" | ".NaN" | ".NAN" => Err(UnsupportedYaml(line))
			_ => YamlNumber.read(text, line)
		}
	}

	key : Str, U64 -> Try(Str, YamlLex.Err)
	key = |text, line| {
		value = match Str.to_utf8(text).get(0) {
			Ok('"') | Ok('\'') => {
				(decoded, next) = YamlLex.quoted(Str.to_utf8(text), 0, line)?
				_ = (if (next == Str.count_utf8_bytes(text)) Ok({}) else Err(InvalidYaml(line)))?
				Ok(String(decoded))
			}
			_ => plain(text, line)
		}?
		match value {
			String(name) => Ok(name)
			_ => Err(UnsupportedYaml(line))
		}
	}
}
