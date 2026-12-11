## JSON codec for data whose shape isn't known at compile time.
import DataValue
import JsonDecode
import JsonEncode
import JsonCompact
import JsonPrettifier
import JsonValidator

JsonCodec :: [].{

	## Decimal numbers retain their token, not a rounded floating-point value.
	Value : DataValue
	Version : JsonValidator.Version

	## RFC 4627 requires an object/array root. RFC 7159/8259 allow any value.
	validate : Str, Version -> Try({}, [InvalidJson(U64), InvalidUtf8(U64), TooDeep])
	validate = |text, version| JsonValidator.check_version(Str.to_utf8(text), version)

	## Exactly one JSON value, with at most 128 nested containers.
	## Object keys are decoded strings, duplicate keys keep the last value.
	decode : Str -> Try(Value, [InvalidJson(U64)])
	decode = JsonDecode.read

	## Keys are sorted. Invalid number tokens and excessive nesting fail.
	encode : Value -> Try(Str, [InvalidNumber(Str), TooDeep])
	encode = JsonEncode.write

	## Validate and remove whitespace outside strings, without reordering keys.
	compact : Str -> Try(Str, [InvalidJson(U64)])
	compact = JsonCompact.read

	## Stable keys, exact numbers, two-space indentation and a final newline.
	format : Str -> Try(Str, [InvalidJson(U64), InvalidNumber(Str), TooDeep])
	format = |text| {
		encoded = encode(decode(text)?)?
		Ok(JsonPrettifier.reindent_str(encoded, Spaces(2)).concat("\n"))
	}
}

expect JsonCodec.decode("null") == Ok(Null)
expect JsonCodec.decode(" [ true, false, -0, 1.2300e+40, \"x\" ] ") == Ok(Array([Boolean(True), Boolean(False), Number("-0"), Number("1.2300e+40"), String("x")]))
expect JsonCodec.decode("{\"a\":1,\"a\":2}") == Ok(Object(Dict.from_list([("a", Number("2"))])))
expect JsonCodec.decode("{\"a\":{\"b\":[]}}") == Ok(Object(Dict.from_list([("a", Object(Dict.from_list([("b", Array([]))])))])))
expect JsonCodec.decode("\"\\u0061\\n\\t\\b\\f\\r\\/\\\\\\\"\"") == Ok(String("a\n\t\u(0008)\u(000C)\r/\\\""))
expect JsonCodec.decode("\"\\ud83d\\ude00\"") == Ok(String("😀"))
expect JsonCodec.decode("\"é😀\"") == Ok(String("é😀"))
expect JsonCodec.decode("9007199254740993123456789") == Ok(Number("9007199254740993123456789"))
expect ["", "[1,]", "{a:1}", "01", "true false", "1e", "\"\\x\""].map(JsonCodec.decode).all(Try.is_err)
expect JsonCodec.decode("[1,]") == Err(InvalidJson(3))
expect JsonCodec.decode(Str.repeat("[", 128).concat("0").concat(Str.repeat("]", 128))).is_ok()
expect JsonCodec.decode(Str.repeat("[", 129).concat("0").concat(Str.repeat("]", 129))) == Err(InvalidJson(128))
expect JsonCodec.encode(Object(Dict.from_list([("z", Number("1e+400")), ("a", String("<>&\n"))]))) == Ok("{\"a\":\"<>&\\n\",\"z\":1e+400}")
expect JsonCodec.encode(Array([Null, Boolean(True), Object(Dict.empty())])) == Ok("[null,true,{}]")
expect ["", "NaN", "Infinity", "+1", "01", "0x10", "1_0", "1 ", "null"].map(|token| JsonCodec.encode(Number(token))) == ["", "NaN", "Infinity", "+1", "01", "0x10", "1_0", "1 ", "null"].map(|token| Err(InvalidNumber(token)))
expect JsonCodec.encode(List.repeat(0, 129).fold(Null, |value, _| Array([value]))) == Err(TooDeep)
expect JsonCodec.compact(" { \"b\" : 1.00, \"a\" : \" x \\\" y \" } ") == Ok("{\"b\":1.00,\"a\":\" x \\\" y \"}")
expect JsonCodec.compact("{\"a\":1, \"a\":2}") == Ok("{\"a\":1,\"a\":2}")
expect JsonCodec.compact("[1,]") == Err(InvalidJson(3))
expect JsonCodec.format("{\"z\":1.20e+4,\"a\":[]}") == Ok("{\n  \"a\": [],\n  \"z\": 1.20e+4\n}\n")
expect ["[]", "{}", "\"\""].map(JsonCodec.decode) == [Ok(Array([])), Ok(Object(Dict.empty())), Ok(String(""))]
expect ["\"\\ud800\"", "\"\\udc00\"", "{\"\\ud800\":1}"].map(JsonCodec.decode).all(Try.is_err)
expect JsonCodec.decode("[\"é\",]") == Err(InvalidJson(6))
expect JsonCodec.decode("{\"a\":1,\"\\u0061\":2}") == Ok(Object(Dict.from_list([("a", Number("2"))])))
expect JsonCodec.encode(Object(Dict.from_list([("é", Null), ("z", Null), ("aa", Null), ("a", Null), ("", Null)]))) == Ok("{\"\":null,\"a\":null,\"aa\":null,\"z\":null,\"é\":null}")
expect JsonCodec.encode(List.repeat(0, 128).fold(Null, |value, _| Array([value]))).is_ok()
expect JsonCodec.encode(Object(Dict.from_list([("x", Number("NaN"))]))) == Err(InvalidNumber("NaN"))
expect JsonCodec.compact(" [ \"\\\\\", \"\\\"\", \"a b\" ] ") == Ok("[\"\\\\\",\"\\\"\",\"a b\"]")
expect JsonCodec.format("null true") == Err(InvalidJson(5))
expect [Rfc4627, Rfc7159, Rfc8259].all(|version| JsonCodec.validate("{\"a\":[1,true]}", version) == Ok({}))
expect JsonCodec.validate(" true", Rfc4627) == Err(InvalidJson(1))
expect [Rfc7159, Rfc8259].all(|version| JsonCodec.validate("true", version) == Ok({}))
expect [Rfc4627, Rfc7159, Rfc8259].all(|version| JsonCodec.validate("[1,]", version) == Err(InvalidJson(3)))
expect JsonCodec.validate("\"\\ud800\"", Rfc8259) == Ok({})
expect JsonCodec.validate(Str.repeat("[", 129).concat("0").concat(Str.repeat("]", 129)), Rfc8259) == Ok({})
expect JsonValidator.check_version(['"', 0xFF, '"'], Rfc8259) == Err(InvalidUtf8(1))
expect JsonValidator.check_version(['"', 0xC0, 0xAF, '"'], Rfc7159) == Err(InvalidUtf8(1))
expect JsonCodec.validate(Str.repeat("[", 10001).concat("0").concat(Str.repeat("]", 10001)), Rfc8259) == Err(TooDeep)
expect [Rfc4627, Rfc7159, Rfc8259].all(|version| JsonCodec.validate(Str.repeat("[", 10000).concat("0").concat(Str.repeat("]", 10000)), version) == Ok({}))
expect JsonCodec.validate(Str.repeat("{\"a\":", 10001).concat("0").concat(Str.repeat("}", 10001)), Rfc8259) == Err(TooDeep)
expect JsonCodec.validate("{\"text\":\"${Str.repeat("[", 10001)}\"}", Rfc8259) == Ok({})
