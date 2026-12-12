## YAML 1.1 integer/float resolution from yaml.org/type, not the 1.2 core schema.
import DataValue
import YamlLex
import YamlNumber
import YamlSexagesimal
import YamlLegacyLex

YamlLegacy :: [].{
	read : Str, U64 -> Try(DataValue, YamlLex.Err)
	read = |token, line| {
		bytes = Str.to_utf8(token)
		signed = bytes.get(0) == Ok('-') or bytes.get(0) == Ok('+')
		raw = Str.from_utf8_lossy(if (signed) bytes.drop_first(1) else bytes)
		sign = if (bytes.get(0) == Ok('-')) "-" else ""
		if YamlLegacyLex.timestamp(raw) {
			return Err(UnsupportedYaml(line))
		}
		if raw.contains(":") {
			return YamlSexagesimal.read(token, line)
		}
		chars = Str.to_utf8(raw)
		(base, body) = YamlLegacyLex.radix(chars)
		if base != 10 and !body.is_empty() and body.all(|byte| YamlLegacyLex.digit(byte, base) or byte == '_') {
			digits = Str.from_utf8_lossy(body.keep_if(|byte| byte != '_'))
			if digits == "" and base != 8 {
				return Err(UnsupportedYaml(line))
			}
			prefix = match base {
				16 => "0x"
				2 => "0b"
				_ => "0o"
			}
			magnitude = if (digits == "") "0" else digits
			value = I64.from_str("${sign}${prefix}${magnitude}") ? |_| UnsupportedYaml(line)
			return Ok(Number(value.to_str()))
		}
		integer = raw == "0" or match chars {
			[first, .. as rest] => first >= '1' and first <= '9' and rest.all(|byte| YamlLegacyLex.digit(byte, 10) or byte == '_')
			_ => False
		}
		if !integer and !YamlLegacyLex.floating(raw) {
			return Ok(String(token))
		}
		clean = Str.from_utf8_lossy(bytes.keep_if(|byte| byte != '_'))
		match YamlNumber.read(clean, line)? {
			Number(number) => Ok(Number(number))
			_ => Err(UnsupportedYaml(line))
		}
	}
}

expect ["685230", "+685_230", "02472256", "0x_0A_74_AE", "0b1010_0111_0100_1010_1110", "190:20:30"].all(|token| YamlLegacy.read(token, 1) == Ok(Number("685230")))
expect ["685_230.15", "190:20:30.15"].all(|token| YamlLegacy.read(token, 1) == Ok(Number("685230.15")))
expect YamlLegacy.read("685.230_15e+03", 1) == Ok(Number("685.23015e+03"))
expect YamlLegacy.read("-0x8000000000000000", 1) == Ok(Number("-9223372036854775808"))
expect ["08", "0o10", "1e3", "1.2e3", "190:60:30", "0:20", "1:000", "0b102", "0XFF"].all(|token| YamlLegacy.read(token, 1) == Ok(String(token)))
expect YamlLegacy.read("-012", 1) == Ok(Number("-10"))
expect YamlLegacy.read("+1:02:03.40", 1) == Ok(Number("3723.40"))
expect YamlLegacy.read("0:20.5", 1) == Ok(Number("20.5"))
expect YamlLegacy.read("18446744073709551615:59", 1) == Err(UnsupportedYaml(1))
expect YamlLegacy.read("0x_", 7) == Err(UnsupportedYaml(7))
expect YamlLegacy.read("0_", 7) == Ok(Number("0"))
expect YamlLegacy.read("1.0e2", 7) == Ok(String("1.0e2"))
