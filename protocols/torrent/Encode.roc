## Bencode encoding. Dictionary keys are written sorted, as the spec requires.
import Value
import ByteOrder

Encode :: [].{
	encode : Value -> List(U8)
	encode = |value| write([], value)
}

write : List(U8), Value -> List(U8)
write = |out, value| match value {
	Integer(number) => out.append('i')
		.concat(Str.to_utf8(number.to_str()))
		.append('e')
	ByteString(bytes) => out.concat(Str.to_utf8(bytes.len().to_str()))
		.append(':')
		.concat(bytes)
	List(items) => items.fold(out.append('l'), write).append('e')
	Dictionary(entries) => {
		sorted = entries.to_list().sort_with(|(left, _), (right, _)| ByteOrder.compare(left, right))
		sorted.fold(out.append('d'), |acc, (key, item)| write(write(acc, ByteString(key)), item)).append('e')
	}
}

expect Encode.encode(Integer(-7)) == Str.to_utf8("i-7e")
expect Encode.encode(List([Integer(1), ByteString(Str.to_utf8("a"))])) == Str.to_utf8("li1e1:ae")
expect Encode.encode(Dictionary(Dict.from_list([(Str.to_utf8("zz"), Integer(1)), (Str.to_utf8("aa"), List([]))]))) == Str.to_utf8("d2:aale2:zzi1ee")
expect [Integer(0), ByteString([]), List([]), Dictionary(Dict.empty())].map(Encode.encode) == ["i0e", "0:", "le", "de"].map(Str.to_utf8)
expect [Integer(-9_223_372_036_854_775_808), Integer(9_223_372_036_854_775_807)].map(Encode.encode) == ["i-9223372036854775808e", "i9223372036854775807e"].map(Str.to_utf8)
expect Encode.encode(ByteString([0, 0xFF, 0x10])) == ['3', ':', 0, 0xFF, 0x10]
expect {
	entries = Dict.from_list([([0xFF], Integer(2)), ([0], Integer(1)), ([], Integer(0))])
	Encode.encode(Dictionary(entries)) == Str.to_utf8("d0:i0e1:")
		.append(0)
		.concat(Str.to_utf8("i1e1:"))
		.append(0xFF)
		.concat(Str.to_utf8("i2ee"))
}
expect {
	value = List([Integer(0), Dictionary(Dict.from_list([(['a'], List([ByteString([]), Integer(-1)]))])), ByteString(['z'])])
	Encode.encode(value) == Str.to_utf8("li0ed1:al0:i-1eee1:ze")
}
expect {
	bytes = List.repeat(0xFF, 65536)
	Encode.encode(ByteString(bytes)) == Str.to_utf8("65536:").concat(bytes)
}
expect Encode.encode(List(List.repeat(Integer(12), 1024))) == Str.to_utf8("l".concat(Str.repeat("i12e", 1024)).concat("e"))
