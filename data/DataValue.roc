## A decoded data tree. Numbers retain their original decimal token.
DataValue := [Null, Boolean(Bool), Number(Str), String(Str), Array(List(DataValue)), Object(Dict(Str, DataValue))].{
	Path : List([Key(Str), Index(U64)])

	is_eq : DataValue, DataValue -> Bool
	is_eq = |left, right| match (left, right) {
		(Null, Null) => True
		(Boolean(left_bool), Boolean(right_bool)) => left_bool == right_bool
		(Number(left_token), Number(right_token)) => left_token == right_token
		(String(left_text), String(right_text)) => left_text == right_text
		(Array(left_items), Array(right_items)) => left_items == right_items
		(Object(left_fields), Object(right_fields)) => left_fields == right_fields
		_ => False
	}

	## Object entries in raw UTF-8 lexical order, shared by data operations.
	entries : Dict(Str, DataValue) -> List((Str, DataValue))
	entries = |fields| fields.to_list().sort_with(|(left, _), (right, _)| compare_bytes(Str.to_utf8(left), Str.to_utf8(right)))
}

compare_bytes : List(U8), List(U8) -> [Before, Same, After]
compare_bytes = |left, right| match (left, right) {
	([], []) => Same
	([], _) => Before
	(_, []) => After
	([left_byte, .. as left_rest], [right_byte, .. as right_rest]) => match left_byte.order_relative_to(right_byte) {
		Same => compare_bytes(left_rest, right_rest)
		order => order
	}
}

expect Number("1") != Number("1.0")
expect Object(Dict.from_list([("a", Array([Null]))])) == Object(Dict.from_list([("a", Array([Null]))]))
