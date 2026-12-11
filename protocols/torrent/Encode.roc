## Bencode encoding. Dictionary keys are written sorted, as the spec requires.
import Bencoded
import ByteOrder

Encode :: [].{
	encode : Bencoded -> List(U8)
	encode = |value| match value {
		Integer(number) => Str.to_utf8("i${number.to_str()}e")
		ByteString(bytes) => Str.to_utf8("${bytes.len().to_str()}:").concat(bytes)
		List(items) => ['l'].concat(items.join_map(encode)).append('e')
		Dictionary(entries) => {
			sorted = entries.to_list().sort_with(|(left, _), (right, _)| ByteOrder.compare(left, right))
			['d'].concat(sorted.join_map(|(key, item)| encode(ByteString(key)).concat(encode(item)))).append('e')
		}
	}
}

expect Encode.encode(Integer(-7)) == Str.to_utf8("i-7e")
expect Encode.encode(List([Integer(1), ByteString(Str.to_utf8("a"))])) == Str.to_utf8("li1e1:ae")
expect Encode.encode(Dictionary(Dict.from_list([(Str.to_utf8("zz"), Integer(1)), (Str.to_utf8("aa"), List([]))]))) == Str.to_utf8("d2:aale2:zzi1ee")
