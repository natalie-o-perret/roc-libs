## Pure YAML 1.2 configuration subset, with string-keyed mappings.
# shortcut: aliases, tags, multiline scalars and multi-document streams need dedicated grammar before claiming YAML 1.2 compliance.
import DataValue
import YamlLex
import YamlDecode
import YamlEncode

YamlCodec :: [].{
	Value : DataValue
	decode : Str -> Try(Value, YamlLex.Err)
	decode = YamlDecode.read
	encode : Value -> Try(Str, [InvalidNumber(Str), TooDeep])
	encode = YamlEncode.write
	format : Str -> Try(Str, [InvalidYaml(U64), UnsupportedYaml(U64), InvalidNumber(Str), TooDeep])
	format = |text| encode(decode(text)?)
}

expect YamlCodec.decode("") == Ok(Null)
expect YamlCodec.decode("# comment\n---\nname: 'it''s Roc'\nenabled: true\nports: [80, 443,]\n...") == Ok(Object(Dict.from_list([("name", String("it's Roc")), ("enabled", Boolean(True)), ("ports", Array([Number("80"), Number("443")]))])))
expect YamlCodec.decode("users:\n  - name: Alex\n    admin: false\n  - name: Sam\n    admin: true\nempty:\n") == Ok(Object(Dict.from_list([("users", Array([Object(Dict.from_list([("name", String("Alex")), ("admin", Boolean(False))])), Object(Dict.from_list([("name", String("Sam")), ("admin", Boolean(True))]))])), ("empty", Null)])))
expect YamlCodec.decode("list:\n- one\n- two\nnext: yes") == Ok(Object(Dict.from_list([("list", Array([String("one"), String("two")])), ("next", String("yes"))])))
expect YamlCodec.decode("[null, ~, TRUE, false, 012, +1, -.5, 1., 1e+02, 0xFF, 0o10]") == Ok(Array([Null, Null, Boolean(True), Boolean(False), Number("12"), Number("1"), Number("-0.5"), Number("1.0"), Number("1e+02"), Number("255"), Number("8")]))
expect YamlCodec.decode("{a: one, 'b': [two, {c: three}], empty:}").is_ok()
expect YamlCodec.decode("url: https://example.test/x#fragment # comment\ntext: \"# inside\"").is_ok()
expect ["a: 1\na: 2", "a: {b: 1, b: 2}", "a: [1,,2]", "a: [1 2", "a: 1\n  b: 2", "a:\n\tb: 2", "true: value", "{1: value}", "[a: b]", "a: \"unterminated", "a: '\u(0000)'"].map(YamlCodec.decode).all(Try.is_err)
expect ["x: &anchor value", "x: *alias", "x: !!str value", "x: |\n  text", "x: >\n  text", "%YAML 1.2\n---\nx: 1", "---\nx: 1\n---\nx: 2", "x: .inf"].map(YamlCodec.decode).all(Try.is_err)
expect YamlCodec.format("z: yes\na: null") == Ok("{\"a\":null,\"z\":\"yes\"}\n")
expect {
	value = Object(Dict.from_list([("controls", String("\u(0000)\u(007f)\u(0080)\u(FFFF)\n\t😀")), ("values", Array([Null, Boolean(False), Number("-0"), Array([]), Object(Dict.empty())]))]))
	YamlCodec.encode(value).map_ok(YamlCodec.decode) == Ok(Ok(value))
}
expect YamlCodec.decode("'quoted # key': 'not # a comment' # trailing\ntext: 'He said \"hello\"'") == Ok(Object(Dict.from_list([("quoted # key", String("not # a comment")), ("text", String("He said \"hello\""))])))
expect YamlCodec.decode("a: 1\na: 2") == Err(InvalidYaml(2))
expect YamlCodec.decode("\u(FEFF)---\r\nx: 1\ry: 2\r\n...").is_ok()
expect YamlCodec.decode("- - one\n  - two\n- - three") == Ok(Array([Array([String("one"), String("two")]), Array([String("three")])]))
expect YamlCodec.decode("-    name: Alex\n     empty: {}\n-    name: Sam").is_ok()
expect YamlCodec.decode("[yes, no, on, off, 2026-12-11, 1_000, 0b10, 0xZZ, tRuE]") == Ok(Array([String("yes"), String("no"), String("on"), String("off"), String("2026-12-11"), String("1_000"), String("0b10"), String("0xZZ"), String("tRuE")]))
expect YamlCodec.decode("[+.5, 000, -001, 00.20e-01, 123456789012345678901234567890]") == Ok(Array([Number("0.5"), Number("0"), Number("-1"), Number("0.20e-01"), Number("123456789012345678901234567890")]))
expect ["---\tvalue", "...\tvalue", "x: 0x8000000000000000", "x: .NaN", "x: \"\\ud800\"", "x: text\n  continuation", "x: {\n  y: 1\n}", "x: plain [brackets]", "x: it's plain"].map(YamlCodec.decode).all(Try.is_err)
expect YamlCodec.decode(Str.repeat("[", 128).concat("null").concat(Str.repeat("]", 128))).is_ok()
expect YamlCodec.decode(Str.repeat("[", 129).concat("null").concat(Str.repeat("]", 129))).is_err()
expect {
	lines = List.repeat(0, 128).map_with_index(|_, index| "${Str.repeat(" ", index)}-\n")
	YamlCodec.decode(Str.join_with(lines, "")).is_ok()
}
expect {
	lines = List.repeat(0, 129).map_with_index(|_, index| "${Str.repeat(" ", index)}-\n")
	YamlCodec.decode(Str.join_with(lines, "")).is_err()
}
expect YamlCodec.encode(Number("NaN")) == Err(InvalidNumber("NaN"))
expect YamlCodec.encode(List.repeat(0, 129).fold(Null, |value, _| Array([value]))) == Err(TooDeep)
expect List.repeat(0, 256).map_with_index(
	|_, index| {
		code = index.to_u32_wrap()
		text = Str.from_utf32_be([24, 16, 8, 0].map(|shift| code.shr_zf_wrap(shift).to_u8_wrap()))?
		value = Object(Dict.from_list([(text, String(text))]))
		Ok(YamlCodec.encode(value).map_ok(YamlCodec.decode) == Ok(Ok(value)))
	},
).all(|result| result == Ok(True))
expect YamlCodec.decode("{\"a\":1, '\\u0061':2}").is_ok()
expect YamlCodec.decode("{\"a\":1, \"\\u0061\":2}").is_err()
expect ["x: a\u(007f)", "x: a\u(0080)", "x: a\u(FFFF)", "x: a\u(0001)"].map(YamlCodec.decode).all(Try.is_err)
