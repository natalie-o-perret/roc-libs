# shortcut: base-60 magnitude is bounded to U64, add arbitrary-precision accumulation if larger values are needed.
import DataValue
import YamlLex

YamlSexagesimal :: [].{
	read : Str, U64 -> Try(DataValue, YamlLex.Err)
	read = |token, line| {
		bytes = Str.to_utf8(token)
		signed = bytes.get(0) == Ok('-') or bytes.get(0) == Ok('+')
		raw = Str.from_utf8_lossy(if (signed) bytes.drop_first(1) else bytes)
		(integral, fraction) = match raw.split_on(".") {
			[whole] => (whole, Absent)
			[whole, fractional] => (whole, Present(fractional))
			_ => {
				return Ok(String(token))
			}
		}
		parts = integral.split_on(":")
		(first, rest) = match parts {
			[head, .. as tail] if !tail.is_empty() => (head, tail)
			_ => {
				return Ok(String(token))
			}
		}
		first_bytes = Str.to_utf8(first)
		first_ok = match first_bytes {
			[head, .. as tail] => digit(head) and (fraction != Absent or head != '0') and tail.all(|byte| digit(byte) or byte == '_')
			_ => False
		}
		fraction_ok = match fraction {
			Absent => True
			Present(value) => Str.to_utf8(value).all(|byte| digit(byte) or byte == '_')
		}
		_ = if !first_ok or !fraction_ok or !rest.all(component) {
			return Ok(String(token))
		} else {}
		start = U64.from_str(Str.from_utf8_lossy(first_bytes.keep_if(|byte| byte != '_'))) ? |_| UnsupportedYaml(line)
		value = rest.fold_try(
			start,
			|acc, part| {
				next = U64.from_str(part) ? |_| UnsupportedYaml(line)
				scaled = acc.times_try(60) ? |_| UnsupportedYaml(line)
				scaled.plus_try(next).map_err(|_| UnsupportedYaml(line))
			},
		)?
		tail = match fraction {
			Absent => ""
			Present(text) => {
				clean = Str.from_utf8_lossy(Str.to_utf8(text).keep_if(|byte| byte != '_'))
				".${if (clean == "") "0" else clean}"
			}
		}
		Ok(Number("${if (bytes.get(0) == Ok('-')) "-" else ""}${value.to_str()}${tail}"))
	}
}

digit : U8 -> Bool
digit = |byte| byte >= '0' and byte <= '9'

component : Str -> Bool
component = |text| match Str.to_utf8(text) {
	[one] => digit(one)
	[tens, ones] => tens >= '0' and tens <= '5' and digit(ones)
	_ => False
}
