import XmlNode
import XmlChars
import XmlLex
import XmlEscape

XmlEncode :: [].{
	write : XmlNode.Document -> Try(Str, [InvalidXmlValue, TooDeep])
	write = |document| write_version(document, V1_0)
	write_version : XmlNode.Document, XmlNode.Version -> Try(Str, [InvalidXmlValue, TooDeep])
	write_version = |document, version| {
		_ = (if (version == V1_1 and !document.declaration) Err(InvalidXmlValue) else Ok({}))?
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
		before = document.before.map_try(|item| node(item, 0, version))?
		root = node(document.root, 0, version)?
		after = document.after.map_try(|item| node(item, 0, version))?
		number = if (version == V1_1) "1.1" else "1.0"
		declaration = if (document.declaration) "<?xml version=\"${number}\" encoding=\"UTF-8\"?>" else ""
		Ok(declaration.concat(Str.join_with(before, "")).concat(root).concat(Str.join_with(after, "")))
	}
}

node : XmlNode, U64, XmlNode.Version -> Try(Str, [InvalidXmlValue, TooDeep])
node = |value, depth, version| match value {
	Element(element) if depth < 128 => {
		_ = name(element.name)?
		(_, attributes) = element.attributes.fold_try(
			([], ""),
			|(seen, out), (key, text)| {
				_ = name(key)?
				encoded = XmlEscape.write(text, True, version)?
				_ = (if (!seen.contains(key)) Ok({}) else Err(InvalidXmlValue))?
				Ok((seen.append(key), "${out} ${key}=\"${encoded}\""))
			},
		)?
		children = element.children.map_try(|item| node(item, depth + 1, version))?
		if (children.is_empty()) Ok("<${element.name}${attributes}/>") else Ok("<${element.name}${attributes}>${Str.join_with(children, "")}</${element.name}>")
	}
	Element(_) => Err(TooDeep)
	Text(text) => XmlEscape.write(text, False, version)
	Comment(text) => {
		_ = chars(text, version)?
		if (text.contains("--") or text.ends_with("-") or normalised(text, version)) Err(InvalidXmlValue) else Ok("<!--${text}-->")
	}
	Instruction(value_pi) => {
		_ = name(value_pi.target)?
		_ = chars(value_pi.data, version)?
		leading_space = XmlLex.space(Str.to_utf8(value_pi.data), 0) > 0
		if (XmlLex.reserved(value_pi.target) or value_pi.data.contains("?>") or normalised(value_pi.data, version) or leading_space) Err(InvalidXmlValue) else Ok("<?${value_pi.target}${if (value_pi.data == "") "" else " "}${value_pi.data}?>")
	}
}

name : Str -> Try({}, [InvalidXmlValue])
name = |text| {
	bytes = Str.to_utf8(text)
	(_, end) = XmlLex.name(bytes, 0) ? |_| InvalidXmlValue
	if (end == bytes.len()) Ok({}) else Err(InvalidXmlValue)
}

chars : Str, XmlNode.Version -> Try({}, [InvalidXmlValue])
chars = |text, version| XmlChars.check(Str.to_utf8(text), 0, version, True).map_err(|_| InvalidXmlValue)

normalised : Str, XmlNode.Version -> Bool
normalised = |text, version| text.contains("\r") or (version == V1_1 and (text.contains("\u(0085)") or text.contains("\u(2028)")))
