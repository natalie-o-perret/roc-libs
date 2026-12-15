## Read or replace existing nodes with RFC 6901 JSON pointers.
import DataValue
import DataPointer

DataPath :: [].{
	Err : [InvalidPointer, TooDeep, MissingKey(Str), IndexOutOfBounds(U64), ExpectedContainer]
	get : DataValue, Str -> Try(DataValue, Err)
	get = |value, pointer| DataPointer.decode(pointer)?.fold_try(value, child)
	set : DataValue, Str, DataValue -> Try(DataValue, Err)
	set = |value, pointer, replacement| replace(value, DataPointer.decode(pointer)?, replacement)
}

child : DataValue, Str -> Try(DataValue, DataPath.Err)
child = |value, key| match value {
	Object(fields) => fields.get(key).map_err(|_| MissingKey(key))
	Array(items) => {
		index = DataPointer.index(key)?
		items.get(index).map_err(|_| IndexOutOfBounds(index))
	}
	_ => Err(ExpectedContainer)
}

replace : DataValue, List(Str), DataValue -> Try(DataValue, DataPath.Err)
replace = |value, path, replacement| match path {
	[] => Ok(replacement)
	[key, .. as rest] => {
		existing = child(value, key)?
		next = replace(existing, rest, replacement)?
		match value {
			Object(fields) => Ok(Object(fields.insert(key, next)))
			Array(items) => {
				index = DataPointer.index(key)?
				Ok(Array(items.map_with_index(|item, pos| if (pos == index) next else item)))
			}
			_ => Err(ExpectedContainer)
		}
	}
}

sample : DataValue
sample = Object(Dict.from_list([("a/b", Array([String("ok")])), ("", Number("1e400")), ("0", Null)]))
expect DataPath.get(sample, "/a~1b/0") == Ok(String("ok"))
expect DataPath.get(sample, "/") == Ok(Number("1e400"))
expect DataPath.get(sample, "/0") == Ok(Null)
expect DataPath.get(sample, "") == Ok(sample)
expect DataPath.get(sample, "/a~1b/00") == Err(InvalidPointer)
expect DataPath.get(sample, "/a~1b/2") == Err(IndexOutOfBounds(2))
expect DataPath.get(sample, "/missing") == Err(MissingKey("missing"))
expect DataPath.set(sample, "/a~1b/0", Number("9007199254740993")).map_ok(|value| DataPath.get(value, "/a~1b/0")) == Ok(Ok(Number("9007199254740993")))
expect DataPath.get(sample, "/a~1b/0") == Ok(String("ok"))
expect DataPath.set(sample, "", Null) == Ok(Null)
expect DataPath.set(sample, "/missing", Null) == Err(MissingKey("missing"))
expect DataPath.set(Array([]), "/0", Null) == Err(IndexOutOfBounds(0))
expect DataPath.set(Null, "/x", Null) == Err(ExpectedContainer)
