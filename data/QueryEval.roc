import QueryProgram
import QueryBuiltin
import DataValue

QueryEval :: [].{
	run : QueryProgram, DataValue -> Try(List(DataValue), [QueryTypeError, TooManyResults])
	run = |program, value| match program {
		Identity => Ok([value])
		Literal(literal) => Ok([literal])
		Field(key) => match value {
			Object(fields) => Ok([fields.get(key).ok_or(Null)])
			Null => Ok([Null])
			_ => Err(QueryTypeError)
		}
		Index(index) => match value {
			Array(items) => {
				if index < 0 {
					distance = (-(index + 1)).to_u64_wrap() + 1
					return Ok([if (distance > items.len()) Null else items.get(items.len() - distance).ok_or(Null)])
				}
				Ok([items.get(index.to_u64_wrap()).ok_or(Null)])
			}
			Null => Ok([Null])
			_ => Err(QueryTypeError)
		}
		Each => match value {
			Array(items) => bounded(items)
			Object(fields) => bounded(DataValue.entries(fields).map(|(_, item)| item))
			_ => Err(QueryTypeError)
		}
		Pipe(stages) => stages.fold_try([value], |values, stage| walk(stage, values))
		Map(inner) => match value {
			Array(items) => Ok([Array(walk(inner, items)?)])
			Object(fields) => Ok([Array(walk(inner, DataValue.entries(fields).map(|(_, item)| item))?)])
			_ => Err(QueryTypeError)
		}
		Collect(inner) => run(inner, value).map_ok(|items| [Array(items)])
		Project(fields) => fields.fold_try(
			[Dict.empty()],
			|objects, (key, inner)| {
				values = run(inner, value)?
				objects.fold_try(
					[],
					|out, object| {
						if values.len() > 100_000 - out.len() {
							return Err(TooManyResults)
						}
						Ok(out.concat(values.map(|item| object.insert(key, item))))
					},
				)
			},
		).map_ok(|objects| objects.map(|object| Object(object)))
		Select(inner) => run(inner, value).map_ok(|results| results.keep_if(QueryBuiltin.truthy).map(|_| value))
		Builtin("values") => Ok(if (value == Null) [] else [value])
		Builtin(name) => QueryBuiltin.run(name, value).map_ok(|item| [item])
	}
	collect : List(DataValue) -> DataValue
	collect = |items| match items {
		[] => Null
		[one] => one
		_ => Array(items)
	}
}

walk : QueryProgram, List(DataValue) -> Try(List(DataValue), [QueryTypeError, TooManyResults])
walk = |program, items| items.fold_try(
	[],
	|out, item| {
		values = QueryEval.run(program, item)?
		if values.len() > 100_000 - out.len() {
			return Err(TooManyResults)
		}
		Ok(out.concat(values))
	},
)

bounded : List(DataValue) -> Try(List(DataValue), [TooManyResults])
bounded = |items| if (items.len() > 100_000) Err(TooManyResults) else Ok(items)
