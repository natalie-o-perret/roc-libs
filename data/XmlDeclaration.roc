import XmlNode
import XmlLex
import XmlAttrs

XmlDeclaration :: [].{
	read : List(U8), XmlNode.Version -> Try((Bool, U64), XmlNode.Err)
	read = |bytes, expected| {
		start = if (XmlLex.starts(bytes, 0, "\u(FEFF)")) 3 else 0
		present = XmlLex.starts(bytes, start, "<?xml") and XmlLex.space(bytes, start + 5) > start + 5
		if !present {
			return missing(expected, start)
		}
		(attributes, next, ending) = XmlAttrs.read(bytes, start + 5, [], expected)?
		header = Str.from_utf8_lossy(bytes.sublist({ start, len: next - start }))
		if ending != Declaration {
			return Err(InvalidXml(start))
		}
		invalid_text = header.contains("&") or header.contains("\u(0085)") or header.contains("\u(2028)")
		if invalid_text {
			return Err(InvalidXml(start))
		}
		(number, rest) = match attributes {
			[("version", value), .. as tail_attrs] => (value, tail_attrs)
			_ => {
				return Err(InvalidXml(start))
			}
		}
		declared = match number {
			"1.0" => Ok(V1_0)
			"1.1" => Ok(V1_1)
			_ => Err(UnsupportedXmlVersion(number))
		}?
		if declared != expected {
			return Err(XmlVersionMismatch({ expected, declared }))
		}
		_ = tail(rest, start)?
		Ok((True, start))
	}
}

missing : XmlNode.Version, U64 -> Try((Bool, U64), XmlNode.Err)
missing = |expected, start| match expected {
	V1_0 => Ok((False, start))
	V1_1 => Err(XmlVersionMismatch({ expected, declared: V1_0 }))
}

tail : List((Str, Str)), U64 -> Try({}, XmlNode.Err)
tail = |attributes, pos| match attributes {
	[] => Ok({})
	[("encoding", encoding)] => if (utf8(encoding)) Ok({}) else Err(UnsupportedXml(pos))
	[("standalone", "yes")] | [("standalone", "no")] => Err(UnsupportedXml(pos))
	[("encoding", _), ("standalone", "yes")] | [("encoding", _), ("standalone", "no")] => Err(UnsupportedXml(pos))
	_ => Err(InvalidXml(pos))
}

utf8 : Str -> Bool
utf8 = |text| Str.to_utf8(text).map(|byte| if (byte >= 'A' and byte <= 'Z') byte + 32 else byte) == ['u', 't', 'f', '-', '8']
