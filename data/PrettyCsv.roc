import DataValue
import JsonCodec
import PrettyTable

PrettyCsv :: [].{
	render : DataValue -> Try(Str, [ExpectedRows, InvalidNumber(Str), TooDeep])
	render = |value| {
		rows = match value {
			Null => []
			Object(fields) => [fields]
			_ => PrettyTable.rows(value)?
		}
		if rows.is_empty() {
			return Ok("")
		}
		merged = rows.fold(Dict.empty(), |fields, row| fields.insert_all(row))
		columns = DataValue.entries(merged).map(|(key, _)| key)
		records = rows.map_try(
			|row| columns.map_try(
				|key| match row.get(key) {
					Err(_) | Ok(Null) => Ok("")
					Ok(String(text)) => Ok(text)
					Ok(other) => JsonCodec.encode(other)
				},
			),
		)?
		Ok(Str.join_with(records.prepend(columns).map(line), ""))
	}
}

line = |fields| Str.join_with(fields.map(quote), ",").concat("\n")

quote = |text| {
	if text.contains(",") or text.contains("\"") or text.contains("\n") or text.contains("\r") or text.starts_with(" ") or text.starts_with("\t") {
		return "\"${text.replace_each("\"", "\"\"")}\""
	}
	text
}

expect PrettyCsv.render(Object(Dict.from_list([("name", String("a,b\"c")), ("id", Number("1"))]))) == Ok("id,name\n1,\"a,b\"\"c\"\n")
expect PrettyCsv.render(Array([Object(Dict.from_list([("a", Number("1"))])), Object(Dict.from_list([("b", Null)]))])) == Ok("a,b\n1,\n,\n")
expect PrettyCsv.render(Null) == Ok("")
expect PrettyCsv.render(Number("1")) == Err(ExpectedRows)
