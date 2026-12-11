## JSON-style flow documents are YAML 1.2, with no ambiguous scalar spelling.
import DataValue
import JsonCodec

YamlEncode :: [].{
	write : DataValue -> Try(Str, [InvalidNumber(Str), TooDeep])
	write = |value| {
		json = JsonCodec.encode(value)?
		Ok(Str.from_utf8_lossy(escaped(Str.to_utf8(json), [])).concat("\n"))
	}
}

escaped : List(U8), List(U8) -> List(U8)
escaped = |bytes, out| match bytes {
	[] => out
	[127, .. as rest] => escaped(rest, out.concat(Str.to_utf8("\\u007f")))
	[0xC2, byte, .. as rest] if byte >= 0x80 and byte <= 0x9F and byte != 0x85 => {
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
	[byte, .. as rest] => escaped(rest, out.append(byte))
}
