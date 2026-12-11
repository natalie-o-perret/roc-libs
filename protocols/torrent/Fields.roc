## Typed access to the fields of a bencoded dictionary.
import Bencoded
import MetaTypes

Fields :: [].{
	Dictionary : Dict(List(U8), Bencoded)

	get : Dictionary, Str -> Try(Bencoded, [KeyNotFound])
	get = |dict, name| dict.get(Str.to_utf8(name))

	as_dict : Bencoded, Str -> Try(Dictionary, MetaTypes.MetaInfoErr)
	as_dict = |value, name| match value {
		Dictionary(entries) => Ok(entries)
		_ => Err(WrongType(name))
	}

	required : Dictionary, Str -> Try(Bencoded, MetaTypes.MetaInfoErr)
	required = |dict, name| get(dict, name).map_err(|_| Missing(name))

	int : Dictionary, Str -> Try(I64, MetaTypes.MetaInfoErr)
	int = |dict, name| match required(dict, name)? {
		Integer(number) => Ok(number)
		_ => Err(WrongType(name))
	}

	bytes : Dictionary, Str -> Try(List(U8), MetaTypes.MetaInfoErr)
	bytes = |dict, name| match required(dict, name)? {
		ByteString(value) => Ok(value)
		_ => Err(WrongType(name))
	}

	utf8 : List(U8), Str -> Try(Str, MetaTypes.MetaInfoErr)
	utf8 = |value, name| Str.from_utf8(value).map_err(|_| NotUtf8(name))

	## Go ignores optional fields of the wrong type, so this does too.
	optional_str : Dictionary, Str -> Str
	optional_str = |dict, name| match get(dict, name) {
		Ok(ByteString(value)) => Str.from_utf8(value).ok_or("")
		_ => ""
	}

	optional_int : Dictionary, Str -> I64
	optional_int = |dict, name| match get(dict, name) {
		Ok(Integer(number)) => number
		_ => 0
	}

	## A list of lists of strings, skipping anything else.
	str_lists : Dictionary, Str -> List(List(Str))
	str_lists = |dict, name| match get(dict, name) {
		Ok(List(rows)) => rows.join_map(
			|row| match row {
				List(items) => [items.join_map(str_of)]
				_ => []
			},
		)
		_ => []
	}
}

str_of : Bencoded -> List(Str)
str_of = |value| match value {
	ByteString(text) => Str.from_utf8(text).map_ok(|valid| [valid]).ok_or([])
	_ => []
}

sample = Dict.from_list([(Str.to_utf8("n"), Integer(3)), (Str.to_utf8("s"), ByteString(Str.to_utf8("hi"))), (Str.to_utf8("l"), List([List([ByteString(Str.to_utf8("a")), Integer(1)]), Integer(2)]))])

expect Fields.int(sample, "n") == Ok(3)
expect Fields.int(sample, "s") == Err(WrongType("s"))
expect Fields.bytes(sample, "x") == Err(Missing("x"))
expect Fields.optional_str(sample, "s") == "hi"
expect Fields.optional_str(sample, "n") == ""
expect Fields.optional_int(sample, "s") == 0
expect Fields.str_lists(sample, "l") == [["a"]]
expect Fields.utf8([0xFF], "name") == Err(NotUtf8("name"))
