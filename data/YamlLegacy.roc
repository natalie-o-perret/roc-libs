## YAML 1.1 integer/float resolution from yaml.org/type, not the 1.2 core schema.
import DataValue
import YamlLex
import YamlNumber
import YamlSexagesimal

YamlLegacy :: [].{
	read : Str, U64 -> Try(DataValue, YamlLex.Err)
	read = |token, line| {
		bytes = Str.to_utf8(token)
		signed = bytes.get(0) == Ok('-') or bytes.get(0) == Ok('+')
		raw = Str.from_utf8_lossy(if (signed) bytes.drop_first(1) else bytes)
		sign = if (bytes.get(0) == Ok('-')) "-" else ""
		_ = (if (timestamp(raw)) Err(UnsupportedYaml(line)) else Ok({}))?
		_ = if raw.contains(":") {
			return YamlSexagesimal.read(token, line)
		} else {}
		chars = Str.to_utf8(raw)
		(base, body) = if (raw.starts_with("0x")) (16.U8, chars.drop_first(2)) else if (raw.starts_with("0b")) (2, chars.drop_first(2)) else if (raw.starts_with("0") and chars.len() > 1) (8, chars.drop_first(1)) else (10, chars)
		if base != 10 and !body.is_empty() and body.all(|byte| digit(byte, base) or byte == '_') {
			digits = Str.from_utf8_lossy(body.keep_if(|byte| byte != '_'))
			_ = (if (digits == "" and base != 8) Err(UnsupportedYaml(line)) else Ok({}))?
			prefix = if (base == 16) "0x" else if (base == 2) "0b" else "0o"
			value = I64.from_str("${sign}${prefix}${if (digits == "") "0" else digits}") ? |_| UnsupportedYaml(line)
			Ok(Number(value.to_str()))
		} else {
			integer = raw == "0" or match chars {
				[first, .. as rest] => first >= '1' and first <= '9' and rest.all(|byte| digit(byte, 10) or byte == '_')
				_ => False
			}
			if integer or floating(raw) {
				clean = Str.from_utf8_lossy(bytes.keep_if(|byte| byte != '_'))
				match YamlNumber.read(clean, line)? {
					Number(number) => Ok(Number(number))
					_ => Err(UnsupportedYaml(line))
				}
			} else Ok(String(token))
		}
	}
}

digit : U8, U8 -> Bool
digit = |byte, base| (byte >= '0' and byte <= '9' and byte - '0' < base) or (base == 16 and ((byte >= 'a' and byte <= 'f') or (byte >= 'A' and byte <= 'F')))

floating : Str -> Bool
floating = |raw| {
	lower = Str.from_utf8_lossy(Str.to_utf8(raw).map(|byte| if (byte == 'E') 'e' else byte))
	coefficient = match lower.split_on("e") {
		[only] => only
		[before, exponent] => {
			exp_bytes = Str.to_utf8(exponent)
			_ = if !(exp_bytes.get(0) == Ok('+') or exp_bytes.get(0) == Ok('-')) or exp_bytes.len() < 2 or !exp_bytes.drop_first(1).all(|byte| digit(byte, 10)) {
				return False
			} else {}
			before
		}
		_ => {
			return False
		}
	}
	match coefficient.split_on(".") {
		[whole, fraction] => {
			whole_ok = whole == "" or match Str.to_utf8(whole) {
				[first, .. as rest] => digit(first, 10) and rest.all(|byte| digit(byte, 10) or byte == '_')
				_ => False
			}
			whole_ok and Str.to_utf8(fraction).all(|byte| digit(byte, 10) or byte == '_')
		}
		_ => False
	}
}

timestamp : Str -> Bool
timestamp = |raw| {
	bytes = Str.to_utf8(raw)
	bytes.len() >= 10 and bytes.get(4) == Ok('-') and bytes.get(7) == Ok('-') and [0, 1, 2, 3, 5, 6, 8, 9].all(
		|index| match bytes.get(index) {
			Ok(byte) => digit(byte, 10)
			_ => False
		},
	) and (
		bytes.len() == 10 or match bytes.get(10) {
			Ok('T') | Ok('t') | Ok(' ') | Ok('\t') => True
			_ => False
		}
	)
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
