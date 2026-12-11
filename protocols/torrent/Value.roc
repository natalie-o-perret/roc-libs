## A bencoded value. Byte strings stay bytes, since torrents carry binary
## data such as piece hashes. Dictionary keys are byte strings too.
Value := [Integer(I64), ByteString(List(U8)), List(List(Value)), Dictionary(Dict(List(U8), Value))].{

	## Where decoding failed, as a byte offset into the input.
	DecodeErr : [UnexpectedEnd, UnexpectedByte(U64), InvalidInteger(U64), InvalidLength(U64), UnsortedKeys(U64), TooDeep(U64), TrailingBytes(U64)]

	is_eq : Value, Value -> Bool
	is_eq = |left, right| match (left, right) {
		(Integer(left_number), Integer(right_number)) => left_number == right_number
		(ByteString(left_bytes), ByteString(right_bytes)) => left_bytes == right_bytes
		(List(left_items), List(right_items)) => left_items == right_items
		(Dictionary(left_entries), Dictionary(right_entries)) => left_entries == right_entries
		_ => False
	}
}

expect Integer(1) == Integer(1)
expect List([ByteString([1])]) != List([ByteString([2])])
expect Dictionary(Dict.from_list([([97], Integer(1))])) == Dictionary(Dict.from_list([([97], Integer(1))]))
