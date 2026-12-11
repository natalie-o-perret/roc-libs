import XmlNode
import XmlChars
import XmlLex
import XmlRead
import XmlAttrs

XmlDecode :: [].{
	read : Str -> Try(XmlNode.Document, XmlNode.Err)
	read = |text| {
		bytes = XmlLex.normalise(Str.to_utf8(text))
		_ = XmlChars.check(bytes, 0)?
		start = if (XmlLex.starts(bytes, 0, "\u(FEFF)")) 3 else 0
		(declaration, pos) = (
			if XmlLex.starts(bytes, start, "<?xml") and XmlLex.space(bytes, start + 5) > start + 5 {
				(attributes, next, ending) = XmlAttrs.read(bytes, start + 5, [])?
				_ = (if (ending == Declaration and declaration_attrs(attributes) and !bytes.sublist({ start, len: next - start }).contains('&')) Ok({}) else Err(UnsupportedXml(start)))?
				Ok((True, next))
			} else Ok((False, start))
		)?
		(before, root, after) = top(bytes, pos, [], Absent, [])?
		Ok({ declaration, before, root, after })
	}
}

declaration_attrs : List((Str, Str)) -> Bool
declaration_attrs = |attributes| match attributes {
	[("version", "1.0")] => True
	[("version", "1.0"), ("encoding", encoding)] => encoding == "UTF-8" or encoding == "utf-8"
	_ => False
}

top : List(U8), U64, List(XmlNode), [Absent, Present(XmlNode)], List(XmlNode) -> Try((List(XmlNode), XmlNode, List(XmlNode)), XmlNode.Err)
top = |bytes, pos, before, root, after| {
	if (pos >= bytes.len()) match root {
		Present(value) => Ok((before, value, after))
		_ => Err(InvalidXml(pos))
	} else {
		_ = (if (XmlLex.starts(bytes, pos, "<![CDATA[")) Err(InvalidXml(pos)) else Ok({}))?
		(item, next) = XmlRead.node(bytes, pos, 0)?
		match (item, root) {
			(Element(_), Absent) => top(bytes, next, before, Present(item), after)
			(Element(_), _) => Err(InvalidXml(pos))
			(Text(_), _) if XmlLex.space(bytes, pos) != next => Err(InvalidXml(pos))
			(_, Absent) => top(bytes, next, before.append(item), root, after)
			_ => top(bytes, next, before, root, after.append(item))
		}
	}
}
