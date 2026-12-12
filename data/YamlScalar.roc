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
		if reserved or ambiguous {
			return Err(UnsupportedYaml(line))
		}
		if bytes.any(|byte| ['"', '\'', '[', ']', '{', '}'].contains(byte)) {
			return Err(UnsupportedYaml(line))
		}
		if text.contains(": ") or text.contains(":\t") or text.ends_with(":") {
			return Err(UnsupportedYaml(line))
		}
		if version == V1_1 and ["y", "Y", "yes", "Yes", "YES", "on", "On", "ON"].contains(text) {
			return Ok(Boolean(True))
		}
		if version == V1_1 and ["n", "N", "no", "No", "NO", "off", "Off", "OFF"].contains(text) {
			return Ok(Boolean(False))
		}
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
				if next != Str.count_utf8_bytes(text) {
					return Err(InvalidYaml(line))
				}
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
