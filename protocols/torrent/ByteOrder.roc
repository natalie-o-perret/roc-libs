## Raw byte order, which is how bencode sorts dictionary keys.
ByteOrder :: [].{
	compare : List(U8), List(U8) -> [Before, Same, After]
	compare = |left, right| match (left, right) {
		([], []) => Same
		([], _) => Before
		(_, []) => After
		([left_byte, .. as left_rest], [right_byte, .. as right_rest]) =>
			match left_byte.order_relative_to(right_byte) {
				Same => compare(left_rest, right_rest)
				order => order
			}
	}
}

expect ByteOrder.compare([], []) == Same
expect ByteOrder.compare([1], [1, 0]) == Before
expect ByteOrder.compare([2], [1, 9]) == After
expect ByteOrder.compare(Str.to_utf8("bar"), Str.to_utf8("foo")) == Before
