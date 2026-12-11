import XmlNode
import XmlChars

XmlEscape :: [].{
	write : Str, Bool, XmlNode.Version -> Try(Str, [InvalidXmlValue])
	write = |text, attribute, version| collect(Str.to_utf8(text), 0, attribute, version, []).map_ok(Str.from_utf8_lossy)
}

collect : List(U8), U64, Bool, XmlNode.Version, List(U8) -> Try(List(U8), [InvalidXmlValue])
collect = |bytes, pos, attribute, version, out| {
	if (pos == bytes.len()) Ok(out) else {
		(code, next) = XmlChars.point(bytes, pos) ? |_| InvalidXmlValue
		_ = (if (XmlChars.valid(code, version)) Ok({}) else Err(InvalidXmlValue))?
		reference = code == 13 or (attribute and (code == 9 or code == 10)) or (version == V1_1 and (XmlChars.restricted(code) or code == 133 or code == 8232))
		encoded = if (reference) "&#${code.to_str()};" else match code {
			38 => "&amp;"
			60 => "&lt;"
			62 => "&gt;"
			34 if attribute => "&quot;"
			_ => ""
		}
		chunk = if (encoded == "") bytes.sublist({ start: pos, len: next - pos }) else Str.to_utf8(encoded)
		collect(bytes, next, attribute, version, out.concat(chunk))
	}
}
