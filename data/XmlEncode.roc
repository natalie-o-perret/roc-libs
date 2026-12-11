import XmlNode
import XmlChars
import XmlLex
import XmlText

XmlEncode :: [].{
	write : XmlNode.Document -> Try(Str, [InvalidXmlValue, TooDeep])
	write = |document| {
		_ = (
			if (
				match document.root {
					Element(_) => True
					_ => False
				}
			) Ok({}) else Err(InvalidXmlValue)
		)?
		_ = document.before.concat(document.after).fold_try(
			{},
			|_, item| match item {
				Element(_) => Err(InvalidXmlValue)
				Text(text) if !XmlChars.whitespace(text) => Err(InvalidXmlValue)
				_ => Ok({})
			},
		)?
		before = document.before.map_try(|item| node(item, 0))?
		root = node(document.root, 0)?
		after = document.after.map_try(|item| node(item, 0))?
		declaration = if (document.declaration) "<?xml version=\"1.0\" encoding=\"UTF-8\"?>" else ""
		Ok(declaration.concat(Str.join_with(before, "")).concat(root).concat(Str.join_with(after, "")))
	}
}

node : XmlNode, U64 -> Try(Str, [InvalidXmlValue, TooDeep])
node = |value, depth| match value {
	Element(element) if depth < 128 => {
		_ = name(element.name)?
		(_, attributes) = element.attributes.fold_try(
			([], ""),
			|(seen, out), (key, text)| {
				_ = name(key)?
				_ = chars(text)?
				_ = (if (!seen.contains(key)) Ok({}) else Err(InvalidXmlValue))?
				Ok((seen.append(key), "${out} ${key}=\"${XmlText.escape(text, True)}\""))
			},
		)?
		children = element.children.map_try(|item| node(item, depth + 1))?
		if (children.is_empty()) Ok("<${element.name}${attributes}/>") else Ok("<${element.name}${attributes}>${Str.join_with(children, "")}</${element.name}>")
	}
	Element(_) => Err(TooDeep)
	Text(text) => {
		_ = chars(text)?
		Ok(XmlText.escape(text, False))
	}
	Comment(text) => {
		_ = chars(text)?
		if (text.contains("--") or text.ends_with("-") or text.contains("\r")) Err(InvalidXmlValue) else Ok("<!--${text}-->")
	}
	Instruction(value_pi) => {
		_ = name(value_pi.target)?
		_ = chars(value_pi.data)?
		leading_space = XmlLex.space(Str.to_utf8(value_pi.data), 0) > 0
		if (XmlLex.reserved(value_pi.target) or value_pi.data.contains("?>") or value_pi.data.contains("\r") or leading_space) Err(InvalidXmlValue) else Ok("<?${value_pi.target}${if (value_pi.data == "") "" else " "}${value_pi.data}?>")
	}
}

name : Str -> Try({}, [InvalidXmlValue])
name = |text| {
	bytes = Str.to_utf8(text)
	(_, end) = XmlLex.name(bytes, 0) ? |_| InvalidXmlValue
	if (end == bytes.len()) Ok({}) else Err(InvalidXmlValue)
}

chars : Str -> Try({}, [InvalidXmlValue])
chars = |text| XmlChars.check(Str.to_utf8(text), 0).map_err(|_| InvalidXmlValue)
