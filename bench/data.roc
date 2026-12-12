## Benchmarks for the data package: `roc build bench/data.roc --opt=speed`.
app [main!] {
	data: "../data/main.roc",
	pf: platform "https://github.com/roc-lang/basic-cli/releases/download/0.28.1/7brgwR8YUqfeGrkdfF1V4GPPN7DnP7ftqub9KcrTEZtr.tar.zst",
}

import pf.OsStr
import data.Base64
import data.JsonPrettifier
import data.JsonValidator
import Measure

main! : List(OsStr) => Try({}, _)
main! = |os_args| {
	# a runtime value, so the compiler can't evaluate the work ahead of time
	extra = os_args.len()
	json = json_of(140_000 + extra)
	binary = binary_of(8_000_000 + extra)
	encoded = Base64.encode(binary)
	Measure.time!("JsonPrettifier.reindent", json.len(), 5, || JsonPrettifier.reindent(json, Spaces(2)).len())?
	Measure.time!("JsonValidator.check", json.len(), 5, || JsonValidator.check(json).map_ok(|_| json.len()).ok_or(0))?
	Measure.time!("Base64.encode", binary.len(), 5, || Base64.encode(binary).count_utf8_bytes())?
	Measure.time!("Base64.decode", binary.len(), 5, || Base64.decode(encoded).map_ok(List.len).ok_or(0))
}

## Compact JSON objects with strings, escapes, numbers and nesting, about 107 bytes each.
json_of : U64 -> List(U8)
json_of = |count| {
	item = Str.to_utf8("{\"id\":12345,\"name\":\"item \\\"quoted\\\"\",\"tags\":[\"a\",\"b\"],\"nested\":{\"x\":1.5,\"ok\":true,\"empty\":{}}},")
	items = List.repeat(item, count)
		.join()
		.drop_last(1)
	['['].concat(items).append(']')
}

binary_of : U64 -> List(U8)
binary_of = |count| List.repeat(0, count).map_with_index(|_, index| (index * 31 + 7).to_u8_wrap())
