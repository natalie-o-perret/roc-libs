import DataValue
import ExampleSchema
import ExampleScalar

ExampleNormalise :: [].{
	run : DataValue, DataValue, DataValue, U64, U64 -> Try(ExampleSchema.Result, [InvalidExample, InvalidSchema, UnsupportedSchema, MissingReference, TooDeep, TooLarge])
	run = |root, unresolved, value, depth, budget| {
		if budget == 0 {
			return Err(TooLarge)
		}
		input = if unresolved == Boolean(True) {
			type = match value {
				Array(_) => "array"
				Object(_) => "object"
				Number(_) => "number"
				Boolean(_) => "boolean"
				Null => "null"
				String(_) => "string"
			}
			Object(Dict.from_list([("type", String(type))]))
		} else unresolved
		schema = ExampleSchema.resolve(root, input, depth)?
		if ExampleSchema.get(schema, "format") == String("password") {
			return ExampleSchema.leaf(String("<redacted>"), budget)
		}
		kind = ExampleSchema.kind(schema)
		match (kind, value) {
			("array", Array(items)) => {
				item_schema = ExampleSchema.get(schema, "items")
				child = if (item_schema == Null) Boolean(True) else item_schema
				items.fold_try(
					{ values: [], remaining: budget - 1 },
					|state, item| {
						next = run(root, child, item, depth + 1, state.remaining)?
						Ok({ values: state.values.append(next.value), remaining: next.remaining })
					},
				).map_ok(|result| { value: Array(result.values), remaining: result.remaining })
			}
			("object", Object(fields)) => {
				properties = ExampleSchema.get(schema, "properties")
				additional = ExampleSchema.get(schema, "additionalProperties")
				DataValue.entries(fields).fold_try(
					{ pairs: [], remaining: budget - 1 },
					|state, (key, item)| {
						declared = ExampleSchema.get(properties, key)
						child = if (declared != Null) declared else if (additional != Null) additional else Boolean(True)
						resolved = ExampleSchema.resolve(root, child, depth + 1)?
						if ExampleSchema.get(resolved, "readOnly") == Boolean(True) {
							return Ok(state)
						}
						next = if ExampleSchema.secret(key) or ExampleSchema.get(resolved, "format") == String("password") {
							ExampleSchema.leaf(String("<redacted>"), state.remaining)?
						} else {
							run(root, if (child == Boolean(True)) child else resolved, item, depth + 1, state.remaining)?
						}
						Ok({ pairs: state.pairs.append((key, next.value)), remaining: next.remaining })
					},
				).map_ok(|result| { value: Object(Dict.from_list(result.pairs)), remaining: result.remaining })
			}
			_ => ExampleScalar.normalise(kind, value).map_ok(|next| { value: next, remaining: budget - 1 })
		}
	}
}
