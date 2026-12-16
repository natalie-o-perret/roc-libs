import DataValue
import DataPath

ExampleSchema :: [].{
	Err : [InvalidSchema, UnsupportedSchema, MissingReference, TooDeep, TooLarge]
	Result : { value : DataValue, remaining : U64 }
	leaf : DataValue, U64 -> Try(Result, Err)
	leaf = |value, budget| if (budget == 0) Err(TooLarge) else Ok({ value, remaining: budget - 1 })
	get : DataValue, Str -> DataValue
	get = |value, key| match value {
		Object(fields) => fields.get(key).ok_or(Null)
		_ => Null
	}
	resolve : DataValue, DataValue, U64 -> Try(DataValue, Err)
	resolve = |root, schema, depth| {
		if depth >= 32 {
			return Err(TooDeep)
		}
		match schema {
			Boolean(True) => return Ok(Object(Dict.empty()))
			Object(_) => {}
			_ => return Err(InvalidSchema)
		}
		# shortcut: compositions need schema merging, reject them until that contract is supported.
		if ["allOf", "anyOf", "oneOf", "not", "if"].any(|key| get(schema, key) != Null) {
			return Err(UnsupportedSchema)
		}
		match get(schema, "$ref") {
			Null => Ok(schema)
			String(pointer) if pointer == "#" or pointer.starts_with("#/") => {
				target = DataPath.get(root, pointer.drop_prefix("#")).map_err(|_| MissingReference)?
				resolved = resolve(root, target, depth + 1)?
				match (resolved, schema) {
					(Object(base), Object(overrides)) => Ok(Object(base.insert_all(overrides.remove("$ref"))))
					_ => Err(InvalidSchema)
				}
			}
			String(_) => Err(UnsupportedSchema)
			_ => Err(InvalidSchema)
		}
	}
	kind : DataValue -> Str
	kind = |schema| match get(schema, "type") {
		String(text) => text
		Array(types) => types.find_first(|item| item != String("null")).map_ok(
			|item| match item {
				String(text) => text
				_ => ""
			},
		).ok_or("null")
		_ if get(schema, "items") != Null => "array"
		_ if get(schema, "properties") != Null or get(schema, "additionalProperties") != Null => "object"
		_ => "string"
	}
	secret : Str -> Bool
	secret = |name| ["password", "secret", "token", "api_key", "apikey", "private_key", "credential", "bearer"].any(|marker| name.with_ascii_lowercased().contains(marker))
	string : DataValue -> DataValue
	string = |schema| String(
		match get(schema, "format") {
			String("date") => "2020-05-14"
			String("time") => "23:44:51-07:00"
			String("date-time") => "2020-05-14T23:44:51-07:00"
			String("email") | String("idn-email") => "user@example.com"
			String("hostname") | String("idn-hostname") => "example.com"
			String("ipv4") => "192.0.2.1"
			String("ipv6") => "2001:db8::1"
			String("uuid") => "3e4666bf-d5e5-4aa7-b8ce-cefe41c7568a"
			String("uri") | String("iri") => "https://example.com/"
			String("uri-reference") | String("iri-reference") => "/example"
			String("password") => "<redacted>"
			_ => "string"
		},
	)
}
