## Bounded request examples from JSON Schema, not schema validation.
import DataValue
import ExampleBuild
import ExampleSchema
import JsonCodec

SchemaExample :: [].{
	Err : ExampleSchema.Err

	## Local references resolve against root. Read-only fields are omitted and secrets redacted.
	## Compositions and external references are unsupported. Limits: 32 levels, 4096 nodes.
	request : DataValue, DataValue -> Try(DataValue, Err)
	request = |root, schema| ExampleBuild.run(root, schema, 0, 4096).map_ok(|result| result.value)
}

example = |text| {
	schema = JsonCodec.decode(text)?
	value = SchemaExample.request(schema, schema)?
	JsonCodec.encode(value)
}

expect example("{\"type\":\"string\"}") == Ok("\"string\"")
expect example("{\"type\":\"integer\",\"example\":\"7\"}") == Ok("7")
expect example("{\"type\":\"number\",\"examples\":[\"1.5\"]}") == Ok("1.5")
expect example("{\"type\":\"boolean\",\"default\":\"false\"}") == Ok("false")
expect example("{\"type\":\"integer\",\"example\":\"bad\",\"default\":3}") == Ok("3")
expect example("{\"type\":\"string\",\"example\":\"first\",\"default\":\"second\"}") == Ok("\"first\"")
expect example("{\"type\":\"string\",\"const\":\"yes\",\"enum\":[\"no\"]}") == Ok("\"yes\"")
expect example("{\"type\":\"string\",\"enum\":[\"new\",\"done\"]}") == Ok("\"new\"")
expect example("{\"type\":\"object\",\"const\":[1],\"properties\":{\"id\":{\"type\":\"integer\"}}}") == Ok("{\"id\":1}")
expect example("{\"type\":\"array\",\"items\":{\"type\":\"integer\"},\"example\":[\"1\",\"2\"]}") == Ok("[1,2]")
expect example("{\"type\":\"array\",\"items\":{\"type\":\"boolean\"}}") == Ok("[true]")
expect example("{\"type\":\"object\",\"additionalProperties\":{\"type\":\"boolean\"},\"example\":{\"flag\":\"true\"}}") == Ok("{\"flag\":true}")
expect example("{\"type\":[\"null\",\"string\"],\"format\":\"email\"}") == Ok("\"user@example.com\"")
expect example("{\"type\":\"object\",\"properties\":{\"id\":{\"type\":\"integer\",\"readOnly\":true},\"apiToken\":{\"default\":\"private\"},\"password\":{\"type\":\"string\"}}}") == Ok("{\"apiToken\":\"<redacted>\",\"password\":\"<redacted>\"}")
expect example("{\"type\":\"object\",\"example\":{\"value\":2,\"nested\":{\"secret\":\"private\"}}}") == Ok("{\"nested\":{\"secret\":\"<redacted>\"},\"value\":2}")
expect example("{\"type\":\"string\",\"format\":\"password\",\"example\":\"private\"}") == Ok("\"<redacted>\"")
expect example("{\"$defs\":{\"Id\":{\"type\":\"integer\"}},\"type\":\"object\",\"properties\":{\"id\":{\"$ref\":\"#/$defs/Id\"}}}") == Ok("{\"id\":1}")
expect example("{\"$ref\":\"#/missing\"}") == Err(MissingReference)
expect example("{\"$ref\":\"#\"}") == Err(TooDeep)
expect example("{\"$ref\":\"https://example.com/schema\"}") == Err(UnsupportedSchema)
expect example("{\"oneOf\":[{\"type\":\"string\"}]}") == Err(UnsupportedSchema)
expect example("{\"type\":\"object\",\"example\":{\"id\":2,\"name\":\"ok\"},\"properties\":{\"id\":{\"readOnly\":true}}}") == Ok("{\"name\":\"ok\"}")
expect example("{\"$defs\":{\"Id\":{\"type\":\"integer\",\"default\":1}},\"$ref\":\"#/$defs/Id\",\"default\":2}") == Ok("2")
expect example("{\"properties\":{\"self\":{\"$ref\":\"#\"}}}") == Err(TooDeep)
expect {
	schema = List.repeat(0, 20).fold(Object(Dict.empty()), |child, _| Object(Dict.from_list([("type", String("array")), ("items", child)])))
	SchemaExample.request(schema, schema).is_ok()
}
expect {
	properties = List.repeat(0, 4096).map_with_index(|_, index| (index.to_str(), Object(Dict.empty())))
	schema = Object(Dict.from_list([("type", String("object")), ("properties", Object(Dict.from_list(properties)))]))
	SchemaExample.request(schema, schema) == Err(TooLarge)
}
