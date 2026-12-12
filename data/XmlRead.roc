import XmlNode
import XmlLex
import XmlText
import XmlAttrs

XmlRead :: [].{
	node : List(U8), U64, U64, XmlNode.Version -> Try((XmlNode, U64), XmlNode.Err)
	node = |bytes, pos, depth, version| match bytes.drop_first(pos) {
		['<', '!', '-', '-', ..] => comment(bytes, pos)
		['<', '!', '[', 'C', 'D', 'A', 'T', 'A', '[', ..] => cdata(bytes, pos)
		['<', '?', ..] => instruction(bytes, pos)
		['<', '!', ..] => Err(UnsupportedXml(pos))
		['<', ..] if depth < 128 => element(bytes, pos, depth, version)
		['<', ..] => Err(TooDeep)
		_ => XmlText.read(bytes, pos, '<', version, []).map_ok(|(text, next)| (Text(text), next))
	}
}

comment : List(U8), U64 -> Try((XmlNode, U64), XmlNode.Err)
comment = |bytes, pos| {
	end = XmlLex.until(bytes, pos + 4, "-->")?
	text = Str.from_utf8_lossy(bytes.sublist({ start: pos + 4, len: end - pos - 4 }))
	if text.contains("--") or text.ends_with("-") {
		return Err(InvalidXml(pos))
	}
	Ok((Comment(text), end + 3))
}

cdata : List(U8), U64 -> Try((XmlNode, U64), XmlNode.Err)
cdata = |bytes, pos| {
	end = XmlLex.until(bytes, pos + 9, "]]>")?
	text = Str.from_utf8_lossy(bytes.sublist({ start: pos + 9, len: end - pos - 9 }))
	Ok((Text(text), end + 3))
}

instruction : List(U8), U64 -> Try((XmlNode, U64), XmlNode.Err)
instruction = |bytes, pos| {
	(target, next) = XmlLex.name(bytes, pos + 2)?
	if XmlLex.reserved(target) {
		return Err(InvalidXml(pos))
	}
	after = XmlLex.space(bytes, next)
	if after == next and !XmlLex.starts(bytes, next, "?>") {
		return Err(InvalidXml(next))
	}
	end = XmlLex.until(bytes, after, "?>")?
	data = Str.from_utf8_lossy(bytes.sublist({ start: after, len: end - after }))
	Ok((Instruction({ target, data }), end + 2))
}

element : List(U8), U64, U64, XmlNode.Version -> Try((XmlNode, U64), XmlNode.Err)
element = |bytes, pos, depth, version| {
	(name, next) = XmlLex.name(bytes, pos + 1)?
	(attributes, after, ending) = XmlAttrs.read(bytes, next, [], version)?
	(children, end) = match ending {
		Empty => Ok(([], after))
		Open => content(bytes, after, depth + 1, name, version, [])
		_ => Err(InvalidXml(pos))
	}?
	Ok((Element({ name, attributes, children }), end))
}

content : List(U8), U64, U64, Str, XmlNode.Version, List(XmlNode) -> Try((List(XmlNode), U64), XmlNode.Err)
content = |bytes, pos, depth, name, version, out| match bytes.drop_first(pos) {
	['<', '/', ..] => {
		(closing, next) = XmlLex.name(bytes, pos + 2)?
		after = XmlLex.space(bytes, next)
		if closing != name or bytes.get(after) != Ok('>') {
			return Err(InvalidXml(pos))
		}
		Ok((out, after + 1))
	}
	[] => Err(InvalidXml(pos))
	_ => {
		(item, next) = XmlRead.node(bytes, pos, depth, version)?
		content(bytes, next, depth, name, version, out.append(item))
	}
}
