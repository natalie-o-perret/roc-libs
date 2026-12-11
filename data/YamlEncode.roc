## JSON-style flow documents are YAML 1.2, with no ambiguous scalar spelling.
import DataValue
import JsonCodec
import Data
import YamlLex
import YamlLegacyEncode

YamlEncode :: [].{
	write : DataValue -> Try(Str, [InvalidNumber(Str), TooDeep])
	write = |value| write_version(value, V1_2)
	write_version : DataValue, YamlLex.Version -> Try(Str, [InvalidNumber(Str), TooDeep])
	write_version = |value, version| {
		checked = JsonCodec.encode(value)?
		json = if version == V1_1 {
			prepared = Data.transform(
				value,
				|_, item| Ok(
					match item {
						Number(token) => Number(YamlLegacyEncode.number(token))
						_ => item
					},
				),
			)?
			JsonCodec.encode(prepared)?
		} else checked
		Ok(Str.from_utf8_lossy(escaped(Str.to_utf8(json), [])).concat("\n"))
	}
}

escaped : List(U8), List(U8) -> List(U8)
escaped = |bytes, out| match bytes {
	[] => out
	[127, .. as rest] => escaped(rest, out.concat(Str.to_utf8("\\u007f")))
	[0xC2, byte, .. as rest] if byte >= 0x80 and byte <= 0x9F => {
		code = byte.to_u32()
		hex = [12, 8, 4, 0].map(
			|shift| {
				nibble = code.shr_zf_wrap(shift).bitwise_and(15).to_u8_wrap()
				if (nibble < 10) nibble + '0' else nibble - 10 + 'a'
			},
		)
		escaped(rest, out.concat(['\\', 'u']).concat(hex))
	}
	[0xEF, 0xBF, byte, .. as rest] if byte == 0xBE or byte == 0xBF => escaped(rest, out.concat(Str.to_utf8(if (byte == 0xBE) "\\ufffe" else "\\uffff")))
	[0xE2, 0x80, byte, .. as rest] if byte == 0xA8 or byte == 0xA9 => escaped(rest, out.concat(Str.to_utf8(if (byte == 0xA8) "\\u2028" else "\\u2029")))
	[byte, .. as rest] => escaped(rest, out.append(byte))
}
