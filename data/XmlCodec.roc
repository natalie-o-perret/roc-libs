## XML 1.0 content without DTDs or namespace expansion.
# shortcut: declarations omit standalone metadata, extend the document type before supporting it.
import XmlNode
import XmlDecode
import XmlEncode

XmlCodec :: [].{
	Node : XmlNode
	Document : XmlNode.Document
	decode : Str -> Try(Document, XmlNode.Err)
	decode = XmlDecode.read
	encode : Document -> Try(Str, [InvalidXmlValue, TooDeep])
	encode = XmlEncode.write

	## Compact rendering preserves mixed-content whitespace, never inserts indentation.
	format : Str -> Try(Str, [InvalidXml(U64), UnsupportedXml(U64), InvalidXmlValue, TooDeep])
	format = |text| encode(decode(text)?)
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
