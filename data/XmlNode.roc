## Ordered XML content. Qualified names remain literal, without namespace expansion.
XmlNode := [
	Element({ name : Str, attributes : List((Str, Str)), children : List(XmlNode) }),
	Text(Str),
	Comment(Str),
	Instruction({ target : Str, data : Str }),
].{
	Document : { declaration : Bool, before : List(XmlNode), root : XmlNode, after : List(XmlNode) }
	Version : [V1_0, V1_1]
	Err : [InvalidXml(U64), UnsupportedXml(U64), XmlVersionMismatch({ expected : Version, declared : Version }), UnsupportedXmlVersion(Str), TooDeep]
	FormatErr : [InvalidXml(U64), UnsupportedXml(U64), XmlVersionMismatch({ expected : Version, declared : Version }), UnsupportedXmlVersion(Str), TooDeep, InvalidXmlValue]
	is_eq : XmlNode, XmlNode -> Bool
	is_eq = |left, right| match (left, right) {
		(Element(a), Element(b)) => a == b
		(Text(a), Text(b)) | (Comment(a), Comment(b)) => a == b
		(Instruction(a), Instruction(b)) => a == b
		_ => False
	}
}
