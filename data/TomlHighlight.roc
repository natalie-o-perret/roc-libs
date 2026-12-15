## Highlight the supported TOML grammar without changing comments or layout.
import TomlCodec
import TomlLex
import TomlHighlightLex
import SyntaxHighlight

TomlHighlight :: [].{
	Version : TomlCodec.Version
	Err : TomlLex.Err
	tokens : Str -> Try(List(SyntaxHighlight.Token), Err)
	tokens = |source| tokens_version(source, V1_0)
	tokens_version : Str, Version -> Try(List(SyntaxHighlight.Token), Err)
	tokens_version = |source, version| {
		_ = TomlCodec.validate(source, version)?
		TomlHighlightLex.read(Str.to_utf8(source), version)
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
	source = "# hello\r\n[server.main]\r\nport = 0x1f90 # keep\r\nname = 'é😀'\r\nitems = [{a.b = true}, [false, 1_000]]\r\n"
	TomlHighlight.render(source, False) == Ok(source)
}
expect TomlHighlight.tokens("x={a=true,b=[1,2],c='ok'}").map_ok(|parts| parts.map(|part| part.kind)) == Ok([Key, Punctuation, Punctuation, Key, Punctuation, Boolean, Punctuation, Key, Punctuation, Punctuation, Number, Punctuation, Number, Punctuation, Punctuation, Key, Punctuation, String, Punctuation])
expect TomlHighlight.render("x='''multi'''", True) == Err(UnsupportedToml(2))
expect TomlHighlight.render("x=1\nx=2", True).is_err()
expect {
	source = "x={\n# inside\n a=\"\\e\\xE9\",\n b=[true, false],\n}\n"
	TomlHighlight.render_version(source, V1_1, False) == Ok(source) and TomlHighlight.render(source, True).is_err()
}
expect TomlHighlight.render("x=1", True) == Ok("\u(001b)[36mx\u(001b)[0m=\u(001b)[33m1\u(001b)[0m")
expect {
	sources = ["", "# comment", "'a.b'.c = { x = 'y' }\n[a]\nx = false", "x = [true, # comment\n 'hello', 1_000, +2.5e+4,]\n", "x = [[], {y = [{z = 1}, {}], n = 2}]\n", "x=\"# not comment \\\"é😀\\\"\" # comment\n", "x=+1.00e-02\ny=-0\nz=0b101\n"]
	sources.all(|source| TomlHighlight.render(source, False) == Ok(source) and TomlHighlight.tokens(source).map_ok(|parts| Str.join_with(parts.map(|part| part.text), "")) == Ok(source))
}
expect TomlHighlight.render("x=\"\u(009b)\"", False) == Ok("x=\"\\u009b\"")
expect TomlHighlight.render("x=".concat(Str.repeat("[", 129)).concat("1").concat(Str.repeat("]", 129)), True) == Err(TooDeep)
