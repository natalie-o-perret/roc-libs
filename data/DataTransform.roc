## Post-order transformations see transformed children, without mutating input.
import DataValue

DataTransform :: [].{
	run : DataValue, DataValue.Path, (DataValue.Path, DataValue -> Try(DataValue, err)) -> Try(DataValue, err)
	run = |value, path, change| {
		children = match value {
			Array(items) => items.fold_try(
				([], 0),
				|(out, index), item| {
					next = run(item, path.append(Index(index)), change)?
					Ok((out.append(next), index + 1))
				},
			).map_ok(|(out, _)| Array(out))?
			Object(fields) => DataValue.entries(fields).fold_try(
				Dict.empty(),
				|out, (key, item)| {
					next = run(item, path.append(Key(key)), change)?
					Ok(out.insert(key, next))
				},
			).map_ok(|updated_fields| Object(updated_fields))?
			_ => value
		}
		change(path, children)
	}
}

identity = |value| DataTransform.run(value, [], |_, item| Ok(item))

expect [Null, Boolean(True), Number("1.00"), String("x"), Array([]), Object(Dict.empty())].map(identity) == [Null, Boolean(True), Number("1.00"), String("x"), Array([]), Object(Dict.empty())].map(|value| Ok(value))
expect {
	original = Object(Dict.from_list([("a", Array([Number("2")])), ("b", Number("1"))]))
	result = DataTransform.run(
		original,
		[],
		|_, item| match item {
			Number(token) => Ok(String(token))
			_ => Ok(item)
		},
	)
	result == Ok(Object(Dict.from_list([("a", Array([String("2")])), ("b", String("1"))]))) and original == Object(Dict.from_list([("a", Array([Number("2")])), ("b", Number("1"))]))
}
expect {
	DataTransform.run(
		Array([Number("1")]),
		[],
		|_, item| match item {
			Number(_) => Ok(String("changed"))
			Array([String("changed")]) => Ok(Boolean(True))
			_ => Err(ChildrenNotTransformed)
		},
	) == Ok(Boolean(True))
}
expect {
	DataTransform.run(
		Array([String("a"), String("b")]),
		[],
		|path, item| match path {
			[Index(1)] => Ok(String("selected"))
			_ => Ok(item)
		},
	) == Ok(Array([String("a"), String("selected")]))
}
expect DataTransform.run(Null, [], |_, _| Err(Stop("same error"))) == Err(Stop("same error"))
expect DataTransform.run(Object(Dict.from_list([("z", Null), ("a", Null)])), [], |path, _| Err(Stop(path))) == Err(Stop([Key("a")]))
expect {
	shared = Array([Null])
	DataTransform.run(
		Array([shared, shared]),
		[],
		|path, item| match item {
			Null => Ok(Number(path.len().to_str()))
			_ => Ok(item)
		},
	) == Ok(Array([Array([Number("2")]), Array([Number("2")])]))
}
expect DataTransform.run(Null, [], |path, _| if (path == []) Ok(Array([Null])) else Err(Revisited)) == Ok(Array([Null]))
expect DataTransform.run(Null, [], |_, _| Err({ reason: "stop", code: 4 })) == Err({ reason: "stop", code: 4 })
