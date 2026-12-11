## Pre-order traversal with caller-owned immutable state and unchanged errors.
import DataValue

DataWalk :: [].{
	run : DataValue, DataValue.Path, state, (DataValue.Path, DataValue, state -> Try(state, err)) -> Try(state, err)
	run = |value, path, state, visit| {
		next = visit(path, value, state)?
		match value {
			Array(items) => items.fold_try(
				(next, 0),
				|(current, index), item| {
					visited = run(item, path.append(Index(index)), current, visit)?
					Ok((visited, index + 1))
				},
			).map_ok(|(final, _)| final)
			Object(fields) => DataValue.entries(fields).fold_try(next, |current, (key, item)| run(item, path.append(Key(key)), current, visit))
			_ => Ok(next)
		}
	}
}

paths = |value| DataWalk.run(value, [], [], |path, _, seen| Ok(seen.append(path)))

expect paths(Null) == Ok([[]])
expect paths(Array([])) == Ok([[]])
expect paths(Object(Dict.empty())) == Ok([[]])
expect {
	value = Object(Dict.from_list([("b", Array([String("x"), String("y")])), ("a", Object(Dict.from_list([("d", Number("1")), ("c", Number("2"))])))]))
	paths(value) == Ok([[], [Key("a")], [Key("a"), Key("c")], [Key("a"), Key("d")], [Key("b")], [Key("b"), Index(0)], [Key("b"), Index(1)]])
}
expect DataWalk.run(Array([Null, Null]), [], 0, |_, _, count| Ok(count + 1)) == Ok(3)
expect DataWalk.run(Null, [], {}, |_, _, _| Err(Stop("root"))) == Err(Stop("root"))
expect {
	value = Object(Dict.from_list([("z", Null), ("a", Null)]))
	DataWalk.run(value, [], {}, |path, _, state| if (path == []) Ok(state) else Err(Stop(path))) == Err(Stop([Key("a")]))
}
expect {
	shared = Object(Dict.from_list([("x", Null)]))
	DataWalk.run(Array([shared, shared]), [], 0, |_, _, count| Ok(count + 1)) == Ok(5)
}
expect paths(Object(Dict.from_list([("0", Array([Null]))]))) == Ok([[], [Key("0")], [Key("0"), Index(0)]])
expect DataWalk.run(Null, [], {}, |_, _, _| Err({ reason: "stop", code: 4 })) == Err({ reason: "stop", code: 4 })
