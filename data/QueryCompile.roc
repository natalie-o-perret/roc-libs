import QueryProgram
import QuerySyntax
import QueryPath
import JsonCodec

QueryCompile :: [].{
	read : Str, U64 -> Try(QueryProgram, [InvalidQuery, TooDeep])
	read = |source, depth| {
		if depth >= 64 {
			return Err(TooDeep)
		}
		text = source.trim()
		parts = QuerySyntax.split(text, "|")?
		if parts.len() > 1 {
			if parts.any(|part| part == "") {
				return Err(InvalidQuery)
			}
			return parts.map_try(|part| read(part, depth + 1)).map_ok(|stages| Pipe(stages))
		}
		if ["", ".", "@"].contains(text) {
			return Ok(Identity)
		}
		if ["length", "keys", "values", "first", "last", "reverse", "type", "tostring", "tonumber", "not"].contains(text) {
			return Ok(Builtin(text))
		}
		if text.starts_with("map(") and text.ends_with(")") {
			if text.drop_prefix("map(").drop_suffix(")").trim() == "" {
				return Err(InvalidQuery)
			}
			return read(text.drop_prefix("map(").drop_suffix(")"), depth + 1).map_ok(|inner| Map(inner))
		}
		if text.starts_with("select(") and text.ends_with(")") {
			if text.drop_prefix("select(").drop_suffix(")").trim() == "" {
				return Err(InvalidQuery)
			}
			return read(text.drop_prefix("select(").drop_suffix(")"), depth + 1).map_ok(|inner| Select(inner))
		}
		match JsonCodec.decode(text) {
			Ok(value) => return Ok(Literal(value))
			Err(_) => {}
		}
		if text.starts_with("[") and text.ends_with("]") {
			return read(text.drop_prefix("[").drop_suffix("]"), depth + 1).map_ok(|inner| Collect(inner))
		}
		if text.starts_with("{") and text.ends_with("}") {
			return project(text, depth + 1)
		}
		path = QueryPath.read(text.to_utf8(), [], True)?
		tail = match path.projection {
			None => []
			Some(projection) => [project(projection, depth + 1)?]
		}
		Ok(Pipe(path.steps.concat(tail)))
	}
	project : Str, U64 -> Try(QueryProgram, [InvalidQuery, TooDeep])
	project = |text, depth| {
		inner = text.drop_prefix("{").drop_suffix("}").trim()
		if inner == "" {
			return Ok(Project([]))
		}
		members = QuerySyntax.split(inner, ",")?.map_try(
			|part| {
				match QuerySyntax.split(part, ":")? {
					[key] if key != "" => Ok((name(key)?, Field(name(key)?)))
					[key, value] if key != "" and value != "" => Ok((name(key)?, read(value, depth + 1)?))
					_ => Err(InvalidQuery)
				}
			},
		)?
		if Set.from_list(members.map(|(key, _)| key)).len() != members.len() {
			return Err(InvalidQuery)
		}
		Ok(Project(members))
	}
}

name = |text| match JsonCodec.decode(text) {
	Ok(String(key)) => Ok(key)
	_ if text.to_utf8().all(QueryPath.identifier) => Ok(text)
	_ => Err(InvalidQuery)
}
