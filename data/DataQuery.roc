## Pure compiled selectors with paths, iteration, projection and pipelines.
## This is an explicit query subset, not a complete jq or shorthand interpreter.
import QueryProgram
import QueryCompile
import QueryEval
import DataValue
import JsonCodec

DataQuery :: [].{
	Program : QueryProgram
	Err : [InvalidQuery, TooDeep, QueryTypeError, TooManyResults]
	compile : Str -> Try(Program, Err)
	compile = |text| QueryCompile.read(text, 0)
	apply : Program, DataValue -> Try(DataValue, Err)
	apply = |program, value| QueryEval.run(program, value).map_ok(QueryEval.collect)
	select : DataValue, Str -> Try(DataValue, Err)
	select = |value, query| apply(compile(query)?, value)
}

sample : DataValue
sample = JsonCodec.decode("{\"body\":[{\"id\":1,\"name\":\"Roc\",\"active\":true},{\"id\":2,\"name\":\"Go\",\"active\":false}],\"headers\":{\"Content-Type\":\"application/json\"}}").ok_or(Null)
expect DataQuery.select(sample, "body[0].name") == Ok(String("Roc"))
expect DataQuery.select(sample, ".body[-1].id") == Ok(Number("2"))
expect DataQuery.select(sample, ".body[].name") == Ok(Array([String("Roc"), String("Go")]))
expect DataQuery.select(sample, ".body | map(.name)") == Ok(Array([String("Roc"), String("Go")]))
expect DataQuery.select(sample, ".body[] | select(.active) | .name") == Ok(String("Roc"))
expect DataQuery.select(sample, "[.body[].name]") == Ok(Array([String("Roc"), String("Go")]))
expect DataQuery.select(sample, ".body[0].{id,name}") == Ok(Object(Dict.from_list([("id", Number("1")), ("name", String("Roc"))])))
expect DataQuery.select(sample, ".body[0] | {label: .name}") == Ok(Object(Dict.from_list([("label", String("Roc"))])))
expect DataQuery.select(sample, ".headers[\"Content-Type\"]") == Ok(String("application/json"))
expect DataQuery.select(sample, ".body | length") == Ok(Number("2"))
expect DataQuery.select(String("é🙂"), "length") == Ok(Number("2"))
expect DataQuery.select(sample, ".missing") == Ok(Null)
expect DataQuery.select(sample, "[]") == Ok(Array([]))
expect DataQuery.select(sample, "[1,2]") == Ok(Array([Number("1"), Number("2")]))
expect DataQuery.select(sample, "values") == Ok(sample)
expect DataQuery.select(Null, "[values]") == Ok(Array([]))
expect DataQuery.select(sample, ".body[] | {label: .name}") == Ok(Array([Object(Dict.from_list([("label", String("Roc"))])), Object(Dict.from_list([("label", String("Go"))]))]))
expect [".body |", "map(", ".body + 1", ".body[abc]", "{x:,}", "{x: 1, x: 2}"].all(|text| DataQuery.compile(text).is_err())
