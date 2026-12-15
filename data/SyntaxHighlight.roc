## Shared syntax tokens and a small ANSI palette, without terminal I/O.
import PrettyText

SyntaxHighlight :: [].{
	Kind : [Key, String, Number, Boolean, Null, Comment, Punctuation, Tag, Attribute, Plain]
	Token : { kind : Kind, text : Str }

	## The caller decides whether its output stream supports colour.
	## Document whitespace stays literal. Other terminal controls are escaped.
	render : List(Token), Bool -> Str
	render = |tokens, colour| Str.join_with(
		tokens.map(
			|token| {
				text = PrettyText.layout(token.text)
				code = style(token.kind)
				if (colour and code != "" and !text.is_empty()) "\u(001b)[${code}m${text}\u(001b)[0m" else text
			},
		),
		"",
	)
}

style : SyntaxHighlight.Kind -> Str
style = |kind| match kind {
	Key | Attribute => "36"
	String => "32"
	Number => "33"
	Boolean | Null => "35"
	Comment => "90"
	Tag => "34"
	Punctuation | Plain => ""
}

expect SyntaxHighlight.render([{ kind: Key, text: "name" }], True) == "\u(001b)[36mname\u(001b)[0m"
expect SyntaxHighlight.render([{ kind: String, text: "é😀" }], False) == "é😀"
expect SyntaxHighlight.render([{ kind: Plain, text: "\n\t\u(001b)[31m" }], True) == "\n\t\\u001b[31m"
expect SyntaxHighlight.render([{ kind: Number, text: "1" }, { kind: Plain, text: " " }], True) == "\u(001b)[33m1\u(001b)[0m "
expect SyntaxHighlight.render([], True) == ""
expect {
	cases = [(String, "32"), (Number, "33"), (Boolean, "35"), (Null, "35"), (Comment, "90"), (Tag, "34"), (Attribute, "36")]
	cases.all(|(kind, code)| SyntaxHighlight.render([{ kind, text: "x" }], True) == "\u(001b)[${code}mx\u(001b)[0m")
}
