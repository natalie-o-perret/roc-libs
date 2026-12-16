import DataValue
import ExampleSchema
import ExampleNormalise

ExampleBuild :: [].{
	run : DataValue, DataValue, U64, U64 -> Try(ExampleSchema.Result, ExampleSchema.Err)
	run = |root, unresolved, depth, budget| {
		if budget == 0 {
			return Err(TooLarge)
		}
		schema = ExampleSchema.resolve(root, unresolved, depth)?
		if ExampleSchema.get(schema, "format") == String("password") {
			return ExampleSchema.leaf(String("<redacted>"), budget)
		}
		fields = match schema {
			Object(found) => found
			_ => return Err(InvalidSchema)
		}
		candidates = [fields.get("example"), first(fields.get("examples")), fields.get("const"), fields.get("default"), first(fields.get("enum"))]
		var $remaining = candidates
		while !$remaining.is_empty() {
			match $remaining.first().ok_or(Err(KeyNotFound)) {
				Ok(candidate) => match ExampleNormalise.run(root, schema, candidate, depth, budget) {
					Ok(value) => return Ok(value)
					Err(InvalidExample) => {}
					Err(TooLarge) => return Err(TooLarge)
					Err(TooDeep) => return Err(TooDeep)
					Err(MissingReference) => return Err(MissingReference)
					Err(UnsupportedSchema) => return Err(UnsupportedSchema)
					Err(InvalidSchema) => return Err(InvalidSchema)
				}
				Err(_) => {}
			}
			$remaining = $remaining.drop_first(1)
		}
		match ExampleSchema.kind(schema) {
			"boolean" => ExampleSchema.leaf(Boolean(True), budget)
			"integer" | "number" => ExampleSchema.leaf(Number("1"), budget)
			"null" => ExampleSchema.leaf(Null, budget)
			"string" => ExampleSchema.leaf(ExampleSchema.string(schema), budget)
			"array" => {
				item = ExampleSchema.get(schema, "items")
				if item == Null {
					return ExampleSchema.leaf(Array([Null]), budget - 1)
				}
				run(root, item, depth + 1, budget - 1).map_ok(|next| { value: Array([next.value]), remaining: next.remaining })
			}
			"object" => {
				properties = match ExampleSchema.get(schema, "properties") {
					Null => Dict.empty()
					Object(found) => found
					_ => return Err(InvalidSchema)
				}
				result = DataValue.entries(properties).fold_try(
					{ pairs: [], remaining: budget - 1 },
					|state, (key, child)| {
						resolved = ExampleSchema.resolve(root, child, depth + 1)?
						if ExampleSchema.get(resolved, "readOnly") == Boolean(True) {
							return Ok(state)
						}
						next = if (ExampleSchema.secret(key)) ExampleSchema.leaf(String("<redacted>"), state.remaining)? else run(root, resolved, depth + 1, state.remaining)?
						Ok({ pairs: state.pairs.append((key, next.value)), remaining: next.remaining })
					},
				)?
				if !result.pairs.is_empty() {
					return Ok({ value: Object(Dict.from_list(result.pairs)), remaining: result.remaining })
				}
				match ExampleSchema.get(schema, "additionalProperties") {
					Object(_) as child => run(root, child, depth + 1, budget - 1).map_ok(|next| { value: Object(Dict.from_list([("<any>", next.value)])), remaining: next.remaining })
					Boolean(True) => ExampleSchema.leaf(Object(Dict.from_list([("<any>", Null)])), budget - 1)
					Null | Boolean(False) => ExampleSchema.leaf(Object(Dict.empty()), budget)
					_ => Err(InvalidSchema)
				}
			}
			_ => Err(UnsupportedSchema)
		}
	}
}

first = |result| match result {
	Ok(Array([value, ..])) => Ok(value)
	_ => Err(KeyNotFound)
}
