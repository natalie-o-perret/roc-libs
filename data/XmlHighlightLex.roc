## Scan validated XML without normalising line endings or mixed content.
import HighlightSource
import SyntaxHighlight
import XmlLex
import XmlNode

XmlHighlightLex :: [].{
	read : List(U8), XmlNode.Version -> Try(List(SyntaxHighlight.Token), XmlNode.Err)
	read = |bytes, version| scan(bytes, 0, Text, version, [])
}

Mode : [Text, Name, Attributes]

scan : List(U8), U64, Mode, XmlNode.Version, List(SyntaxHighlight.Token) -> Try(List(SyntaxHighlight.Token), XmlNode.Err)
scan = |bytes, pos, mode, version, out| match bytes.get(pos) {
	Err(_) => Ok(out)
	Ok(byte) => {
		(kind, next, updated) = step(bytes, pos, byte, mode, version)?
		scan(bytes, next, updated, version, out.append(HighlightSource.token(bytes, pos, next, kind)))
	}
}

step : List(U8), U64, U8, Mode, XmlNode.Version -> Try((SyntaxHighlight.Kind, U64, Mode), XmlNode.Err)
step = |bytes, pos, byte, mode, version| match (mode, byte) {
	(Text, '<') => markup(bytes, pos)
	(Text, _) => Ok((Plain, HighlightSource.until(bytes, pos, ['<']), Text))
	(Name, _) => {
		(_, next) = XmlLex.name(bytes, pos)?
		Ok((Tag, next, Attributes))
	}
	(Attributes, '>') => Ok((Punctuation, pos + 1, Text))
	(Attributes, '/') | (Attributes, '=') => Ok((Punctuation, pos + 1, Attributes))
	(Attributes, '"') | (Attributes, '\'') => {
		next = HighlightSource.until(bytes, pos + 1, [byte])
		Ok((String, next + 1, Attributes))
	}
	(Attributes, ' ') | (Attributes, '\t') | (Attributes, '\r') | (Attributes, '\n') => Ok((Plain, XmlLex.space(bytes, pos), Attributes))
	(Attributes, _) if version == V1_1 and XmlLex.starts(bytes, pos, "\u(0085)") => Ok((Plain, pos + 2, Attributes))
	(Attributes, _) if version == V1_1 and XmlLex.starts(bytes, pos, "\u(2028)") => Ok((Plain, pos + 3, Attributes))
	(Attributes, _) => {
		(_, next) = XmlLex.name(bytes, pos)?
		Ok((Attribute, next, Attributes))
	}
}

markup : List(U8), U64 -> Try((SyntaxHighlight.Kind, U64, Mode), XmlNode.Err)
markup = |bytes, pos| {
	if XmlLex.starts(bytes, pos, "<!--") {
		end = XmlLex.until(bytes, pos + 4, "-->")?
		return Ok((Comment, end + 3, Text))
	}
	if XmlLex.starts(bytes, pos, "<![CDATA[") {
		end = XmlLex.until(bytes, pos + 9, "]]>")?
		return Ok((String, end + 3, Text))
	}
	if XmlLex.starts(bytes, pos, "<?") {
		end = XmlLex.until(bytes, pos + 2, "?>")?
		return Ok((Tag, end + 2, Text))
	}
	Ok((Punctuation, pos + (if (XmlLex.starts(bytes, pos, "</")) 2 else 1), Name))
}
