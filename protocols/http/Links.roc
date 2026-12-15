## Parse RFC 8288 Link fields without splitting quoted or URI-contained commas.
Links :: [].{
	parse : Str -> Try(List({ uri : Str, relations : List(Str) }), [InvalidLink, TooLarge])
	parse = |text| {
		if text.count_utf8_bytes() > 65536 {
			return Err(TooLarge)
		}
		parts = split(text.to_utf8(), [], [], False, False, False, ',')?
		parts.map_try(entry)
	}
}

split : List(U8), List(U8), List(Str), Bool, Bool, Bool, U8 -> Try(List(Str), [InvalidLink])
split = |bytes, current, out, angle, quote, escape, delimiter| match bytes {
	[] if angle or quote or escape => Err(InvalidLink)
	[] => Ok(if (current.is_empty()) out else out.append(Str.from_utf8_lossy(current).trim()))
	[byte, .. as rest] => {
		if escape {
			return split(rest, current.append(byte), out, angle, quote, False, delimiter)
		}
		if byte == '\\' and quote {
			return split(rest, current.append(byte), out, angle, quote, True, delimiter)
		}
		if byte == '"' and !angle {
			return split(rest, current.append(byte), out, angle, !quote, False, delimiter)
		}
		if byte == '<' and !quote {
			if angle {
				return Err(InvalidLink)
			}
			return split(rest, current.append(byte), out, True, quote, False, delimiter)
		}
		if byte == '>' and !quote {
			if !angle {
				return Err(InvalidLink)
			}
			return split(rest, current.append(byte), out, False, quote, False, delimiter)
		}
		if byte == delimiter and !angle and !quote {
			return split(rest, [], out.append(Str.from_utf8_lossy(current).trim()), False, False, False, delimiter)
		}
		split(rest, current.append(byte), out, angle, quote, False, delimiter)
	}
}

entry = |text| {
	if !text.starts_with("<") {
		return Err(InvalidLink)
	}
	parts = text.drop_prefix("<").split_first(">").map_err(|_| InvalidLink)?
	parameters = split(parts.after.to_utf8(), [], [], False, False, False, ';')?.map(Str.trim).keep_if(|part| part != "")
	relations = parameters.fold_try(
		[],
		|found, parameter| {
			match parameter.split_first("=") {
				Ok({ before, after }) if before.with_ascii_lowercased() == "rel" => {
					if !found.is_empty() {
						return Err(InvalidLink)
					}
					value = if (after.starts_with("\"") and after.ends_with("\"")) after.drop_prefix("\"").drop_suffix("\"") else after
					Ok(value.split_on(" ").keep_if(|rel| rel != ""))
				}
				_ => Ok(found)
			}
		},
	)?
	Ok({ uri: parts.before, relations })
}

expect Links.parse("</pets?page=2>; rel=\"next\", </pets?page=9>; rel=last").map_ok(|items| items.map(|item| item.relations)) == Ok([["next"], ["last"]])
expect Links.parse("<https://example.test/a,b>; title=\"one,two\"; rel=\"next last\"").map_ok(|items| items.first().map_ok(|item| item.uri)) == Ok(Ok("https://example.test/a,b"))
expect Links.parse("") == Ok([])
expect ["broken", "</x", "</x>; title=\"open", "</x>; rel=next; rel=last"].all(|text| Links.parse(text).is_err())
expect Links.parse("</x>; title=\"a; rel=next; b\"; rel=prev").map_ok(|items| items.first().map_ok(|item| item.relations)) == Ok(Ok(["prev"]))
