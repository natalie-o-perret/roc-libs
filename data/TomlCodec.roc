## Pure TOML configuration codecs. See README for the supported syntax.
# shortcut: multiline strings, dates, special floats and arrays of tables need more grammar before claiming TOML 1.0 compliance.
import DataValue
import TomlDecode
import TomlEncode
import TomlLex

TomlCodec :: [].{
	Value : DataValue
	Version : TomlLex.Version
	decode : Str -> Try(Value, TomlLex.Err)
	decode = TomlDecode.read
	decode_version : Str, Version -> Try(Value, TomlLex.Err)
	decode_version = TomlDecode.read_version

	## UnsupportedToml means unvalidated, not invalid. Limits report TooDeep.
	validate : Str, Version -> Try({}, TomlLex.Err)
	validate = |text, version| decode_version(text, version).map_ok(|_| {})
	encode : Value -> Try(Str, [InvalidTomlValue, TooDeep])
	encode = TomlEncode.write
	format : Str -> Try(Str, [InvalidToml(U64), UnsupportedToml(U64), InvalidTomlValue, TooDeep])
	format = |text| encode(decode(text)?)
	format_version : Str, Version -> Try(Str, [InvalidToml(U64), UnsupportedToml(U64), InvalidTomlValue, TooDeep])
	format_version = |text, version| encode(decode_version(text, version)?)
}

expect TomlCodec.decode("") == Ok(Object(Dict.empty()))
expect TomlCodec.decode("# comment\r\nx = 1\r\n") == Ok(Object(Dict.from_list([("x", Number("1"))])))
expect TomlCodec.decode("x = [true, # comment\n 'hello', 1_000, +2.5e+4,]\n") == Ok(Object(Dict.from_list([("x", Array([Boolean(True), String("hello"), Number("1000"), Number("2.5e+4")]))])))
expect TomlCodec.decode("x = 0x7fff_ffff_ffff_ffff") == Ok(Object(Dict.from_list([("x", Number("9223372036854775807"))])))
expect TomlCodec.decode("x = \"\\u00e9\\U0001F600\"") == Ok(Object(Dict.from_list([("x", String("é😀"))])))
expect TomlCodec.decode("'a.b'.c = { x = 'y' }\n[a]\nx = false") == Ok(Object(Dict.from_list([("a.b", Object(Dict.from_list([("c", Object(Dict.from_list([("x", String("y"))])))]))), ("a", Object(Dict.from_list([("x", Boolean(False))])))])))
expect TomlCodec.decode("[a.b]\nx = 1\n[a]\ny = 2").is_ok()
expect ["a=1\na=2", "a={b=1}\na.c=2", "[a]\n[a]", "a.b=1\n[a]", "x=9223372036854775808", "x=01", "x=1__2", "x={a=1,}", "x=[1 2]", "x=\"\\/\"", "x=\"\\ud800\"", "x='a\nb'", "x=1 y=2", "a=1\ra=2"].map(TomlCodec.decode).all(Try.is_err)
expect ["x=1979-05-27", "[[items]]", "x='''multi\nline'''", "x=nan"].map(TomlCodec.decode).all(Try.is_err)
expect TomlCodec.format("z = 0b101\n[a]\nx = 'hello'") == Ok("\"a\" = {\"x\" = \"hello\"}\n\"z\" = 5\n")
expect TomlCodec.encode(Object(Dict.from_list([("a", Null)]))) == Err(InvalidTomlValue)
expect TomlCodec.encode(Object(Dict.from_list([("a", Number("NaN"))]))) == Err(InvalidTomlValue)
expect TomlCodec.decode("x = ".concat(Str.repeat("[", 129)).concat("1").concat(Str.repeat("]", 129))).is_err()
expect ["x=1_e2", "x=1e_2", "x=f_alse", "x=0x_1", "x=0b1_2", "x=0x1e+2", "x=0x", "x=0o8", "x=-0x1", "x=+", "x=\"\\U00110000\"", "x=\"\\U0000DFFF\"", "x='\u(007f)'", "# \u(0000)"].map(TomlCodec.decode).all(Try.is_err)
expect TomlCodec.decode("a = -9223372036854775808\nb=0o755\nc=0b1010\nd=-0.0").is_ok()
expect TomlCodec.decode("a.b=1\n[a.c]\nx=2").is_ok()
expect ["a=1\n[a]", "[a]\na=1\n[a.a]", "[a.b]\nx=1\na={b=2}\n[a.b.a.c]"].map(TomlCodec.decode).all(Try.is_err)
expect {
	value = Object(Dict.from_list([("control\u(007f)", String("\u(0000)\u(007f)\n\t😀")), ("list", Array([Object(Dict.empty()), Array([]), Number("-0"), Boolean(False)]))]))
	TomlCodec.encode(value).map_ok(TomlCodec.decode) == Ok(Ok(value))
}
expect TomlCodec.decode("[".concat(Str.join_with(List.repeat("a", 128), ".")).concat("]")).is_err()
expect {
	value = Object(Dict.from_list([("a", List.repeat(0, 126).fold(Array([]), |item, _| Array([item])))]))
	TomlCodec.encode(value).map_ok(TomlCodec.decode) == Ok(Ok(value))
}
expect TomlCodec.encode(Object(Dict.from_list([("a", List.repeat(0, 127).fold(Array([]), |item, _| Array([item])))]))) == Err(TooDeep)
expect ["x=0x1p2", "x=0x1.2", "x=0b1e2", "x=0x8000000000000000", "x=1.0_", "x=+_1"].map(TomlCodec.decode).all(Try.is_err)
expect ["x=\"\\e\"", "x=\"\\xE9\"", "x={a=1,}", "x={\na=1\n}", "x={a=1, # comment\nb=2,}"].all(|text| TomlCodec.validate(text, V1_0).is_err() and TomlCodec.validate(text, V1_1) == Ok({}))
expect TomlCodec.decode_version("\"\\x61\" = [\"\\e\\xE9\"]", V1_1) == Ok(Object(Dict.from_list([("a", Array([String("\u(001b)é")]))])))
expect [V1_0, V1_1].all(|version| TomlCodec.validate("a='text'\nb=[true,1]\n[c]\nx=\"\\u00e9\"", version) == Ok({}))
expect [V1_0, V1_1].all(|version| ["x=\"\\xG0\"", "x=\"\\x0\"", "x=\"\\q\"", "x={a=\n1}", "x={a\n=1}", "x=01", "x=unknown", "x={a=1,a=2}"].all(|text| TomlCodec.validate(text, version).is_err()))
expect [V1_0, V1_1].all(|version| TomlCodec.validate("x='''unfinished support'''", version) == Err(UnsupportedToml(2)))
expect TomlCodec.validate("x=9223372036854775808", V1_0) == Err(UnsupportedToml(2))
expect TomlCodec.validate("x=".concat(Str.repeat("[", 129)).concat("0").concat(Str.repeat("]", 129)), V1_1) == Err(TooDeep)
expect TomlCodec.format_version("x={\na=\"\\xE9\",\n}", V1_1) == Ok("\"x\" = {\"a\" = \"é\"}\n")
expect TomlCodec.decode("x={a.b=1,a.c=true}") == Ok(Object(Dict.from_list([("x", Object(Dict.from_list([("a", Object(Dict.from_list([("b", Number("1")), ("c", Boolean(True))])))])))])))
expect TomlCodec.decode("x={ a . 'b.c' = 1, a . d = 2 }") == TomlCodec.decode("x.a.'b.c'=1\nx.a.d=2")
expect TomlCodec.decode("x={ ''.\"\\u00e9\"='ok', ''.z=2 }") == TomlCodec.decode("x.''.'é'='ok'\nx.''.z=2")
expect TomlCodec.decode("x={a.b.c=1,z=0,a.d=2,a.b.e=3}") == TomlCodec.decode("x.a.b.c=1\nx.z=0\nx.a.d=2\nx.a.b.e=3")
expect TomlCodec.decode("x={a.b={c=1},a.d=2}") == TomlCodec.decode("x.a.b={c=1}\nx.a.d=2")
expect TomlCodec.decode("x=[{a.b=1},{a.b=2}]") == TomlCodec.decode("x=[{a={b=1}},{a={b=2}}]")
expect TomlCodec.decode("x={a.b=1,'a.b'=2}") == TomlCodec.decode("x.a.b=1\nx.'a.b'=2")
expect [V1_0, V1_1].all(|version| TomlCodec.validate("x={a.b=1,a.c=2}", version) == Ok({}))
expect [V1_0, V1_1].all(
	|version| ["x={a.b=1}\nx.a.c=2", "x={a.b=1}\n[x.a]", "x={a.b=1}\nx={a.c=2}"].all(
		|text| match TomlCodec.validate(text, version) {
			Err(InvalidToml(_)) => True
			_ => False
		},
	),
)
expect TomlCodec.validate("x={a.b=1,}", V1_0) == Err(InvalidToml(9))
expect TomlCodec.validate("x={a.b=1,}", V1_1) == Ok({})
expect TomlCodec.validate("x={\r\na.b=1, # comment\r\na.c=2,\r\n}", V1_0) == Err(InvalidToml(3))
expect TomlCodec.decode_version("x={\r\na.b=1, # comment\r\na.c=2,\r\n}", V1_1) == TomlCodec.decode("x.a.b=1\nx.a.c=2")
expect TomlCodec.validate("x={a.b=nan}", V1_0) == Err(UnsupportedToml(7))
expect TomlCodec.format("x={a.c=true,a.b=1}") == Ok("\"x\" = {\"a\" = {\"b\" = 1, \"c\" = true}}\n")
expect {
	text = "x={".concat(Str.join_with(List.repeat("a", 127), ".")).concat("=1}")
	match TomlCodec.decode(text) {
		Ok(value) => TomlCodec.encode(value).map_ok(TomlCodec.decode) == Ok(Ok(value))
		Err(_) => False
	}
}
expect TomlCodec.validate("x={".concat(Str.join_with(List.repeat("a", 128), ".")).concat("=1}"), V1_0) == Err(TooDeep)
expect TomlCodec.validate("x={".concat(Str.join_with(List.repeat("a", 127), ".")).concat("=[]}"), V1_1) == Err(TooDeep)
expect TomlCodec.validate("x=[{".concat(Str.join_with(List.repeat("a", 127), ".")).concat("=1}]"), V1_0) == Err(TooDeep)
expect TomlCodec.validate("[section]\nx={".concat(Str.join_with(List.repeat("a", 127), ".")).concat("=1}"), V1_1) == Err(TooDeep)
expect TomlCodec.decode("x=nan_") == Err(InvalidToml(5))
expect TomlCodec.decode("x=0x8000000000000000_") == Err(InvalidToml(20))
expect TomlCodec.decode("x=0x8000000000000000") == Err(UnsupportedToml(2))
expect TomlCodec.decode("a=1\na=nan") == Err(InvalidToml(4))
expect TomlCodec.decode("a={b=1,b=nan}") == Err(InvalidToml(8))
