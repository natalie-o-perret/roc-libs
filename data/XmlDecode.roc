import XmlNode
import XmlChars
import XmlLex
import XmlRead
import XmlDeclaration

XmlDecode :: [].{
	read : Str -> Try(XmlNode.Document, XmlNode.Err)
	read = |text| read_version(text, V1_0)
	read_version : Str, XmlNode.Version -> Try(XmlNode.Document, XmlNode.Err)
	read_version = |text, version| {
		raw = Str.to_utf8(text)
		(declaration, start) = XmlDeclaration.read(raw, version)?
		bytes = XmlLex.normalise(raw, version)
		_ = XmlChars.check(bytes, 0, version, True)?
		pos = if (declaration) XmlLex.until(bytes, start, "?>")? + 2 else start
		(before, root, after) = top(bytes, pos, [], Absent, [], version)?
		Ok({ declaration, before, root, after })
	}
}

top : List(U8), U64, List(XmlNode), [Absent, Present(XmlNode)], List(XmlNode), XmlNode.Version -> Try((List(XmlNode), XmlNode, List(XmlNode)), XmlNode.Err)
top = |bytes, pos, before, root, after, version| {
	if (pos >= bytes.len()) match root {
		Present(value) => Ok((before, value, after))
		_ => Err(InvalidXml(pos))
	} else {
		_ = (if (XmlLex.starts(bytes, pos, "<![CDATA[")) Err(InvalidXml(pos)) else Ok({}))?
		(item, next) = XmlRead.node(bytes, pos, 0, version)?
		match (item, root) {
			(Element(_), Absent) => top(bytes, next, before, Present(item), after, version)
			(Element(_), _) => Err(InvalidXml(pos))
			(Text(_), _) if XmlLex.space(bytes, pos) != next => Err(InvalidXml(pos))
			(_, Absent) => top(bytes, next, before.append(item), root, after, version)
			_ => top(bytes, next, before, root, after.append(item), version)
		}
	}
}
