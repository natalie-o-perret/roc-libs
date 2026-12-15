## Highlight the supported YAML grammar while preserving original source tokens.
import YamlCodec
import YamlLex
import YamlHighlightLex
import SyntaxHighlight

YamlHighlight :: [].{
	Version : YamlCodec.Version
	Err : YamlLex.Err
	tokens : Str -> Try(List(SyntaxHighlight.Token), Err)
	tokens = |source| tokens_version(source, V1_2)
	tokens_version : Str, Version -> Try(List(SyntaxHighlight.Token), Err)
	tokens_version = |source, version| {
		_ = YamlCodec.validate(source, version)?
		YamlHighlightLex.read(Str.to_utf8(source), version)
	}
	render : Str, Bool -> Try(Str, Err)
	render = |source, colour| render_version(source, V1_2, colour)
	render_version : Str, Version, Bool -> Try(Str, Err)
	render_version = |source, version, colour| {
		parts = tokens_version(source, version)?
		Ok(SyntaxHighlight.render(parts, colour))
	}
}

expect {
	source = "\u(FEFF)# hello\r\n---\r\nfull name: Jane Doe # keep\r\nurl: https://example.test/x#fragment\r\nitems: [true, {name: 'it''s Roc', n: 0xFF}]\r\n...\r\n"
	YamlHighlight.render(source, False) == Ok(source)
}
expect YamlHighlight.tokens("{a: [true, 1], b: null}").map_ok(|parts| parts.map(|part| part.kind)) == Ok([Punctuation, Key, Punctuation, Plain, Punctuation, Boolean, Punctuation, Plain, Number, Punctuation, Punctuation, Plain, Key, Punctuation, Plain, Null, Punctuation])
expect YamlHighlight.render("x: &anchor value", True) == Err(UnsupportedYaml(1))
expect YamlHighlight.render("a: 1\na: 2", True).is_err()
expect {
	source = "%YAML 1.1\n---\nenabled: yes\ncount: 012\n"
	YamlHighlight.render_version(source, V1_1, False) == Ok(source) and YamlHighlight.render(source, True).is_err()
}
expect YamlHighlight.tokens_version("yes", V1_1).map_ok(|parts| parts.map(|part| part.kind)) == Ok([Boolean])
expect YamlHighlight.tokens_version("yes", V1_2).map_ok(|parts| parts.map(|part| part.kind)) == Ok([String])
expect YamlHighlight.render("a: true", True) == Ok("\u(001b)[36ma\u(001b)[0m: \u(001b)[35mtrue\u(001b)[0m")
expect {
	sources = ["", "# comment\n", "full name: Jane Doe # keep\n", "a: :foo\nb: ---\nc: ...\n", "{a: [{b: 1}, 2], c: null}", "{\"a\":1, :foo: value, empty:}", "[https://example.test/x#fragment, 'it''s Roc', \"# inside\"]", "- name: Alex\n  admin: false\n- name: Sam\n  admin: true\n", "items:\n- one\n- two\nnext: yes", "a:\n  b: 1\nc: 2\n", "[null, ~, TRUE, false, 012, +1, -.5, 1., 1e+02, 0xFF, 0o10]"]
	sources.all(|source| YamlHighlight.render(source, False) == Ok(source) and YamlHighlight.tokens(source).map_ok(|parts| Str.join_with(parts.map(|part| part.text), "")) == Ok(source))
}
expect YamlHighlight.tokens("a: :foo").map_ok(|parts| parts.map(|part| part.kind)) == Ok([Key, Punctuation, Plain, String])
expect YamlHighlight.tokens("a: ---").map_ok(|parts| parts.map(|part| part.kind)) == Ok([Key, Punctuation, Plain, String])
expect YamlHighlight.tokens("{\"a\":1}").map_ok(|parts| parts.map(|part| part.kind)) == Ok([Punctuation, Key, Punctuation, Number, Punctuation])
expect {
	source = "%YAML 1.1 # version\u(0085)---\u(2028)a: yes\u(2029)b: 012\r"
	YamlHighlight.tokens_version(source, V1_1).map_ok(|parts| Str.join_with(parts.map(|part| part.text), "")) == Ok(source)
}
expect YamlHighlight.render("a: \"\u(009b)\"", False) == Ok("a: \"\\u009b\"")
expect YamlHighlight.tokens_version("# comment\u(0085)---\u(2028)yes", V1_1).map_ok(|parts| parts.map(|part| part.kind)) == Ok([Comment, Plain, Punctuation, Plain, Boolean])
expect YamlHighlight.render("a: ".concat(Str.repeat("[", 129)).concat("1").concat(Str.repeat("]", 129)), True) == Err(TooDeep)
