import DataValue
import YamlLex
import YamlNumber
import YamlLegacy

YamlScalar :: [].{
	plain : Str, U64, YamlLex.Version -> Try(DataValue, YamlLex.Err)
	plain = |text, line, version| {
		bytes = Str.to_utf8(text)
		first = match bytes {
			[byte, ..] => byte
			_ => 0
		}
		reserved = ['!', '&', '*', '|', '>', '@', '%', '`', '[', ']', '{', '}', ',', '#', '"', '\''].contains(first)
		ambiguous = (first == '-' or first == '?' or first == ':') and (bytes.len() == 1 or YamlLex.space(bytes, 1) > 1)
		_ = (if (reserved or ambiguous or bytes.any(|byte| ['"', '\'', '[', ']', '{', '}'].contains(byte)) or text.contains(": ") or text.contains(":\t") or text.ends_with(":")) Err(UnsupportedYaml(line)) else Ok({}))?
		_ = if version == V1_1 and ["y", "Y", "yes", "Yes", "YES", "on", "On", "ON"].contains(text) {
			return Ok(Boolean(True))
		} else {}
		_ = if version == V1_1 and ["n", "N", "no", "No", "NO", "off", "Off", "OFF"].contains(text) {
			return Ok(Boolean(False))
		} else {}
		match text {
			"" | "~" | "null" | "Null" | "NULL" => Ok(Null)
			"true" | "True" | "TRUE" => Ok(Boolean(True))
			"false" | "False" | "FALSE" => Ok(Boolean(False))
			".inf" | ".Inf" | ".INF" | "+.inf" | "+.Inf" | "+.INF" | "-.inf" | "-.Inf" | "-.INF" | ".nan" | ".NaN" | ".NAN" => Err(UnsupportedYaml(line))
			_ => if (version == V1_1) YamlLegacy.read(text, line) else YamlNumber.read(text, line)
		}
	}

	key : Str, U64, YamlLex.Version -> Try(Str, YamlLex.Err)
	key = |text, line, version| {
		value = match Str.to_utf8(text).get(0) {
			Ok('"') | Ok('\'') => {
				(decoded, next) = YamlLex.quoted(Str.to_utf8(text), 0, line)?
				_ = (if (next == Str.count_utf8_bytes(text)) Ok({}) else Err(InvalidYaml(line)))?
				Ok(String(decoded))
			}
			_ => plain(text, line, version)
		}?
		match value {
			String(name) => Ok(name)
			_ => Err(UnsupportedYaml(line))
		}
	}
}
