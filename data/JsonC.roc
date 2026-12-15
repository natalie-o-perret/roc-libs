## JSON with // comments, /* comments */ and trailing commas.
## Normalisation emits strict JSON and does not retain comments.
import JsonCComments
import JsonCComma
import JsonCodec
import DataValue

JsonC :: [].{
	strip : Str -> Try(Str, [InvalidJsonC(U64)])
	strip = |text| JsonCComments.strip(text.to_utf8()).map_ok(|bytes| Str.from_utf8_lossy(JsonCComma.strip(bytes)))
	decode : Str -> Try(DataValue, [InvalidJson(U64), InvalidJsonC(U64)])
	decode = |text| JsonCodec.decode(strip(text)?)
}

expect JsonC.decode("// config\n{\"x\": 1, /* note */ \"a\": [true,],}") == JsonCodec.decode("{\"x\":1,\"a\":[true]}")
expect JsonC.decode("{\"url\":\"https://example.test/a/*b*/\", \"text\":\"//,]}\",}") == JsonCodec.decode("{\"url\":\"https://example.test/a/*b*/\",\"text\":\"//,]}\"}")
expect JsonC.decode("/* open").is_err()
expect JsonC.decode("[1, // last\r\n]") == Ok(Array([Number("1")]))
expect ["[,]", "{,}", "[1,,]", "{\"x\":,}", "{\"x\",}", "true,", "[/* */ ,]"].all(|text| JsonC.decode(text).is_err())
expect JsonC.strip("/*é*/[1,]").map_ok(Str.count_utf8_bytes) == Ok("/*é*/[1,]".count_utf8_bytes())
expect JsonC.decode("[9007199254740993123456789,]") == Ok(Array([Number("9007199254740993123456789")]))
expect JsonC.decode("[\"escaped\\\"//still text\", /*ok*/ null,]") == Ok(Array([String("escaped\"//still text"), Null]))
expect ["[1 /* open]", "\"unterminated", "[true false,]", "[1e,]", "[1/*split*/2]", "[1,/*x*/,]"].all(|text| JsonC.decode(text).is_err())
expect JsonC.strip("//a\r\n[1,/*b\n*/]") == Ok("   \r\n[1    \n  ]")
expect JsonC.decode("[1,".concat(Str.repeat(" ", 100_000)).concat("]")) == Ok(Array([Number("1")]))
