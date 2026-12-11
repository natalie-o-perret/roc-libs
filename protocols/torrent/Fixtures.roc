## Helpers to build bencoded test data.
import Value

Fixtures :: [].{
	dict_of : List((Str, Value)) -> Value
	dict_of = |pairs| Dictionary(Dict.from_list(pairs.map(|(name, value)| (Str.to_utf8(name), value))))

	text : Str -> Value
	text = |value| ByteString(Str.to_utf8(value))

	## `count` piece hashes of zeros.
	zero_hashes : U64 -> Value
	zero_hashes = |count| ByteString(List.repeat(0, 20 * count))
}
