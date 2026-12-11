import XmlNode
import XmlLex
import XmlText

XmlAttrs :: [].{
	read : List(U8), U64, List((Str, Str)) -> Try((List((Str, Str)), U64, [Open, Empty, Declaration]), XmlNode.Err)
	read = |bytes, pos, out| {
		after = XmlLex.space(bytes, pos)
		match bytes.get(after) {
			Ok('>') => Ok((out, after + 1, Open))
			Ok('/') if bytes.get(after + 1) == Ok('>') => Ok((out, after + 2, Empty))
			Ok('?') if bytes.get(after + 1) == Ok('>') => Ok((out, after + 2, Declaration))
			_ if after > pos => {
				(name, next) = XmlLex.name(bytes, after)?
				_ = (if (!out.any(|(key, _)| key == name)) Ok({}) else Err(InvalidXml(after)))?
				equals = XmlLex.space(bytes, next)
				_ = (if (bytes.get(equals) == Ok('=')) Ok({}) else Err(InvalidXml(equals)))?
				start = XmlLex.space(bytes, equals + 1)
				quote = bytes.get(start) ? |_| InvalidXml(start)
				_ = (if (quote == '"' or quote == '\'') Ok({}) else Err(InvalidXml(start)))?
				(value, end) = XmlText.read(bytes, start + 1, quote, [])?
				read(bytes, end + 1, out.append((name, value)))
			}
			_ => Err(InvalidXml(after))
		}
	}
}
