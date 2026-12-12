## XML 1.0 content without DTDs or namespace expansion.
# shortcut: declarations omit standalone metadata, extend the document type before supporting it.
import XmlNode
import XmlDecode
import XmlEncode

XmlCodec :: [].{
	Node : XmlNode
	Document : XmlNode.Document
	Version : XmlNode.Version
	decode : Str -> Try(Document, XmlNode.Err)
	decode = XmlDecode.read
	decode_version : Str, Version -> Try(Document, XmlNode.Err)
	decode_version = XmlDecode.read_version

	## Well-formedness of the supported grammar, not DTD/XSD validity.
	validate : Str, Version -> Try({}, XmlNode.Err)
	validate = |text, version| decode_version(text, version).map_ok(|_| {})
	encode : Document -> Try(Str, [InvalidXmlValue, TooDeep])
	encode = XmlEncode.write
	encode_version : Document, Version -> Try(Str, [InvalidXmlValue, TooDeep])
	encode_version = XmlEncode.write_version

	## Compact rendering preserves mixed-content whitespace, never inserts indentation.
	format : Str -> Try(Str, XmlNode.FormatErr)
	format = |text| encode(decode(text)?)
	format_version : Str, Version -> Try(Str, XmlNode.FormatErr)
	format_version = |text, version| encode_version(decode_version(text, version)?, version)
}

expect XmlCodec.format("<root x='&lt;&amp;&quot;'>hello<b/> world</root>") == Ok("<root x=\"&lt;&amp;&quot;\">hello<b/> world</root>")
expect XmlCodec.format("<?xml version='1.0'?><!--before--><é:根 xmlns:é='urn:x'><![CDATA[a<b]]>&#x1F600;</é:根><?done?>") == Ok("<?xml version=\"1.0\" encoding=\"UTF-8\"?><!--before--><é:根 xmlns:é=\"urn:x\">a&lt;b😀</é:根><?done?>")
expect XmlCodec.decode("<a x='a\t\nb&#9;&#10;&#13;'/>").map_ok(|document| document.root) == Ok(Element({ name: "a", attributes: [("x", "a  b\t\n\r")], children: [] }))
expect XmlCodec.decode("<a>one\r\ntwo\rthree&#13;</a>").map_ok(|document| document.root) == Ok(Element({ name: "a", attributes: [], children: [Text("one\ntwo\nthree\r")] }))
expect ["", "<a>", "<a/><b/>", "<a></b>", "<a x='1' x='2'/>", "<a x='1'y='2'/>", "<a x='<'/>", "<a>]]></a>", "<a><!--a--b--></a>", "<a><!--a---></a>", "<a>&#0;</a>", "<a>&#xD800;</a>", "<a>&#1114112;</a>", "<a>&#999999999999999999999;</a>", "<a>&#X41;</a>", "<a>\u(0000)</a>", "<a>\u(FFFF)</a>", "<a/><?XML?>", "<![CDATA[x]]><a/>", "<1a/>", "<×/>", "<a? >"].map(XmlCodec.decode).all(Try.is_err)
expect ["<!DOCTYPE a SYSTEM 'file:///private'><a/>", "<a>&unknown;</a>", "<?xml version='1.1'?><a/>", "<?xml version='1.0' encoding='UTF-16'?><a/>"].map(XmlCodec.decode).all(Try.is_err)
expect XmlCodec.format("\u(FEFF)<a> &apos; &quot; &#65; </a>") == Ok("<a> ' \" A </a>")
expect XmlCodec.decode(Str.repeat("<a>", 128).concat(Str.repeat("</a>", 128))).is_ok()
expect XmlCodec.decode(Str.repeat("<a>", 129).concat(Str.repeat("</a>", 129))).is_err()
expect {
	document = { declaration: False, before: [], root: Element({ name: "root", attributes: [("key", "\t\n\r<&\"")], children: [Text("<&>\r😀"), Comment("ok"), Instruction({ target: "go", data: "data" })] }), after: [] }
	XmlCodec.encode(document).map_ok(XmlCodec.decode) == Ok(Ok(document))
}
expect ["&#32;<a/>", "<a/>&#10;", "<?xml version='&#49;.0'?><a/>", "<a x=unquoted/>", "<a x='&amp'/>", "<a>&#;</a>", "<a>&#x;</a>"].map(XmlCodec.decode).all(Try.is_err)
expect {
	text = "<root x='&amp;'><child/></root>"
	Str.to_utf8(text).map_with_index(|_, index| XmlCodec.decode(Str.from_utf8_lossy(Str.to_utf8(text).take_first(index)))).all(Try.is_err)
}
expect {
	bad = [Element({ name: "a><injected", attributes: [], children: [] }), Element({ name: "a", attributes: [("b", "1"), ("b", "2")], children: [] }), Element({ name: "a", attributes: [], children: [Comment("--"), Text("\u(0000)")] }), Element({ name: "a", attributes: [], children: [Instruction({ target: "xml", data: "" })] })]
	bad.map(|root| XmlCodec.encode({ declaration: False, before: [], root, after: [] })).all(Try.is_err)
}
expect XmlCodec.decode("<a><?go   data?></a>").is_ok()
expect {
	root = Element({ name: "root", attributes: [], children: [] })
	bad = [Text("outside"), Element({ name: "second", attributes: [], children: [] }), Comment("trailing-"), Comment("\r"), Instruction({ target: "go", data: "?>" }), Instruction({ target: "go", data: " leading" })]
	bad.map(|item| XmlCodec.encode({ declaration: False, before: [item], root, after: [] })).all(Try.is_err)
}
expect {
	root = List.repeat(0, 129).fold(Text(""), |child, _| Element({ name: "a", attributes: [], children: [child] }))
	XmlCodec.encode({ declaration: False, before: [], root, after: [] }) == Err(TooDeep)
}
expect XmlCodec.format("<a>one<![CDATA[two]]>three</a>") == Ok("<a>onetwothree</a>")
expect XmlCodec.decode("<?xml-stylesheet href='local.css'?><a/>").is_ok()
expect XmlCodec.validate("<a/>", V1_1) == Err(XmlVersionMismatch({ expected: V1_1, declared: V1_0 }))
expect XmlCodec.validate("<?xml version='1.1'?><a/>", V1_0) == Err(XmlVersionMismatch({ expected: V1_0, declared: V1_1 }))
expect XmlCodec.validate("<?xml version='1.0'?><a/>", V1_1) == Err(XmlVersionMismatch({ expected: V1_1, declared: V1_0 }))
expect XmlCodec.validate("<?xml version='1.2'?><a/>", V1_1) == Err(UnsupportedXmlVersion("1.2"))
expect XmlCodec.validate("<?xml version='1.0'?><a>&#1;</a>", V1_0).is_err()
expect XmlCodec.validate("<?xml version='1.1'?><a>&#1;</a>", V1_1) == Ok({})
expect XmlCodec.validate("<a>\u(007f)</a>", V1_0) == Ok({})
expect XmlCodec.validate("<?xml version='1.1'?><a>\u(007f)</a>", V1_1).is_err()
expect XmlCodec.decode_version("<?xml version='1.1'?><a>\r\u(0085)\u(0085)\u(2028)</a>", V1_1).map_ok(|document| document.root) == Ok(Element({ name: "a", attributes: [], children: [Text("\n\n\n")] }))
expect XmlCodec.decode_version("<?xml version='1.0'?><a>\r\u(0085)\u(2028)</a>", V1_0).map_ok(|document| document.root) == Ok(Element({ name: "a", attributes: [], children: [Text("\n\u(0085)\u(2028)")] }))
expect ["<?xml version='1.1'?><a>&#0;</a>", "<?xml version='1.1'?><a>\u(0001)</a>", "<?xml version='1.1'?><!--\u(007f)--><a/>", "<?xml version='1.1'\u(0085)?><a/>", "<?xml version='1.1'\u(2028)?><a/>"].all(|text| XmlCodec.validate(text, V1_1).is_err())
expect XmlCodec.format_version("<?xml version='1.1'?><a x='&#x1;&#x85;'>&#x2028;</a>", V1_1) == Ok("<?xml version=\"1.1\" encoding=\"UTF-8\"?><a x=\"&#1;&#133;\">&#8232;</a>")
expect {
	document = XmlCodec.decode_version("<?xml version='1.1'?><a>&#1;&#x85;&#x2028;</a>", V1_1)?
	XmlCodec.encode_version(document, V1_1).map_ok(|text| XmlCodec.decode_version(text, V1_1)) == Ok(Ok(document)) and XmlCodec.encode(document) == Err(InvalidXmlValue)
}
expect XmlCodec.validate("<!DOCTYPE a SYSTEM 'file:///never-read'><a/>", V1_0) == Err(UnsupportedXml(0))
expect XmlCodec.validate(Str.repeat("<a>", 129).concat(Str.repeat("</a>", 129)), V1_0) == Err(TooDeep)
expect [1.U32, 8, 9, 10, 11, 12, 13, 14, 31, 32, 127, 132, 133, 134, 159, 160].all(
	|code| {
		text = "<?xml version='1.1'?><a>&#${code.to_str()};</a>"
		XmlCodec.validate(text, V1_1) == Ok({})
	},
)
expect [1.U32, 8, 11, 12, 14, 31, 127, 132, 134, 159].map(
	|code| {
		character = Str.from_utf32_be([24, 16, 8, 0].map(|shift| code.shr_zf_wrap(shift).to_u8_wrap()))?
		Ok(XmlCodec.validate("<?xml version='1.1'?><a>${character}</a>", V1_1).is_err())
	},
).all(|result| result == Ok(True))
expect XmlCodec.decode("<![CDAT") == Err(UnsupportedXml(0))
expect XmlCodec.decode("<?xml?>") == Err(InvalidXml(0))
expect XmlCodec.decode("<!bad>\u(0000)") == Err(InvalidXml(6))
expect XmlCodec.validate(Str.repeat("<a>", 128).concat("<bad name>"), V1_0) == Err(TooDeep)
