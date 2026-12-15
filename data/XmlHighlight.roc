## XML highlighting validates well-formedness of the codec's supported subset.
import XmlCodec
import XmlNode
import XmlHighlightLex
import SyntaxHighlight

XmlHighlight :: [].{
	Version : XmlCodec.Version
	Err : XmlNode.Err
	tokens : Str -> Try(List(SyntaxHighlight.Token), Err)
	tokens = |source| tokens_version(source, V1_0)
	tokens_version : Str, Version -> Try(List(SyntaxHighlight.Token), Err)
	tokens_version = |source, version| {
		_ = XmlCodec.validate(source, version)?
		XmlHighlightLex.read(Str.to_utf8(source), version)
	}
	render : Str, Bool -> Try(Str, Err)
	render = |source, colour| render_version(source, V1_0, colour)
	render_version : Str, Version, Bool -> Try(Str, Err)
	render_version = |source, version, colour| {
		parts = tokens_version(source, version)?
		Ok(SyntaxHighlight.render(parts, colour))
	}
}

expect {
	source = "\u(FEFF)<?xml version='1.0'?><!--before-->\r\n<é:根 xmlns:é='urn:x' title=\"a>b\">Hi <b/> &amp; <![CDATA[x<y]]></é:根><?done data?>"
	XmlHighlight.render(source, False) == Ok(source)
}
expect XmlHighlight.tokens("<r x='y'>hi<b/></r>").map_ok(|parts| parts.map(|part| part.kind)) == Ok([Punctuation, Tag, Plain, Attribute, Punctuation, String, Punctuation, Plain, Punctuation, Tag, Punctuation, Punctuation, Punctuation, Tag, Punctuation])
expect XmlHighlight.render("<a></b>", True).is_err()
expect XmlHighlight.render("<!DOCTYPE a><a/>", True) == Err(UnsupportedXml(0))
expect {
	source = "<?xml version='1.1'?><r>&#1;</r>"
	XmlHighlight.render_version(source, V1_1, False) == Ok(source) and XmlHighlight.render(source, True).is_err()
}
expect XmlHighlight.render("<r/>", True) == Ok("<\u(001b)[34mr\u(001b)[0m/>")
expect {
	sources = ["<r a='&amp;' b=\"&quot;\">&lt;&#x1f600;</r>", "<!-- <fake/> --><r><![CDATA[</fake>]]></r><!--after-->", "<?before data?><r>one\r\ntwo\rthree<b/> tail</r><?after?>", "<根 атрибут='é😀'/>"]
	sources.all(|source| XmlHighlight.render(source, False) == Ok(source) and XmlHighlight.tokens(source).map_ok(|parts| Str.join_with(parts.map(|part| part.text), "")) == Ok(source))
}
expect {
	source = "<?xml version='1.1'?><r\u(0085)x='y'\u(2028)z='v'/>"
	XmlHighlight.tokens_version(source, V1_1).map_ok(|parts| Str.join_with(parts.map(|part| part.text), "")) == Ok(source)
}
expect XmlHighlight.render(Str.repeat("<a>", 129).concat(Str.repeat("</a>", 129)), True) == Err(TooDeep)
