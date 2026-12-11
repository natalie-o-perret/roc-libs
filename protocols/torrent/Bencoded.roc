## A bencoded value. Byte strings stay bytes, since torrents carry binary
## data such as piece hashes. Dictionary keys are byte strings too.
Bencoded := [Integer(I64), ByteString(List(U8)), List(List(Bencoded)), Dictionary(Dict(List(U8), Bencoded))].{

	## Where decoding failed, as a byte offset into the input.
	DecodeErr : [UnexpectedEnd, UnexpectedByte(U64), InvalidInteger(U64), InvalidLength(U64), UnsortedKeys(U64), TooDeep(U64), TrailingBytes(U64)]

	is_eq : Bencoded, Bencoded -> Bool
	is_eq = |left, right| match (left, right) {
		(Integer(a), Integer(b)) => a == b
		(ByteString(a), ByteString(b)) => a == b
		(List(a), List(b)) => a == b
		(Dictionary(a), Dictionary(b)) => a == b
		_ => False
	}
}

expect Integer(1) == Integer(1)
expect List([ByteString([1])]) != List([ByteString([2])])
expect Dictionary(Dict.from_list([([97], Integer(1))])) == Dictionary(Dict.from_list([([97], Integer(1))]))
