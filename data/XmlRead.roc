import XmlNode
import XmlLex
import XmlText
import XmlAttrs

XmlRead :: [].{
	node : List(U8), U64, U64, XmlNode.Version -> Try((XmlNode, U64), XmlNode.Err)
	node = |bytes, pos, depth, version| {
		if XmlLex.starts(bytes, pos, "<!--") {
			end = XmlLex.until(bytes, pos + 4, "-->")?
			text = Str.from_utf8_lossy(bytes.sublist({ start: pos + 4, len: end - pos - 4 }))
			if (text.contains("--") or text.ends_with("-")) Err(InvalidXml(pos)) else Ok((Comment(text), end + 3))
		} else if XmlLex.starts(bytes, pos, "<![CDATA[") {
			end = XmlLex.until(bytes, pos + 9, "]]>")?
			Ok((Text(Str.from_utf8_lossy(bytes.sublist({ start: pos + 9, len: end - pos - 9 }))), end + 3))
		} else if XmlLex.starts(bytes, pos, "<?") {
			(target, next) = XmlLex.name(bytes, pos + 2)?
			_ = (if (!XmlLex.reserved(target)) Ok({}) else Err(InvalidXml(pos)))?
			after = XmlLex.space(bytes, next)
			_ = (if (after > next or XmlLex.starts(bytes, next, "?>")) Ok({}) else Err(InvalidXml(next)))?
			end = XmlLex.until(bytes, after, "?>")?
			Ok((Instruction({ target, data: Str.from_utf8_lossy(bytes.sublist({ start: after, len: end - after })) }), end + 2))
		} else match bytes.get(pos) {
			Ok('<') if XmlLex.starts(bytes, pos, "<!") => Err(UnsupportedXml(pos))
			Ok('<') if depth < 128 => {
				(name, next) = XmlLex.name(bytes, pos + 1)?
				(attributes, after, ending) = XmlAttrs.read(bytes, next, [], version)?
				(children, end) = match ending {
					Empty => Ok(([], after))
					Open => content(bytes, after, depth + 1, name, version, [])
					_ => Err(InvalidXml(pos))
				}?
				Ok((Element({ name, attributes, children }), end))
			}
			Ok('<') => Err(TooDeep)
			_ => XmlText.read(bytes, pos, '<', version, []).map_ok(|(text, next)| (Text(text), next))
		}
	}
}

content : List(U8), U64, U64, Str, XmlNode.Version, List(XmlNode) -> Try((List(XmlNode), U64), XmlNode.Err)
content = |bytes, pos, depth, name, version, out| {
	if XmlLex.starts(bytes, pos, "</") {
		(closing, next) = XmlLex.name(bytes, pos + 2)?
		after = XmlLex.space(bytes, next)
		if (closing == name and bytes.get(after) == Ok('>')) Ok((out, after + 1)) else Err(InvalidXml(pos))
	} else if (pos >= bytes.len()) Err(InvalidXml(pos)) else {
		(item, next) = XmlRead.node(bytes, pos, depth, version)?
		content(bytes, next, depth, name, version, out.append(item))
	}
}
