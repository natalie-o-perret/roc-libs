## Markdown tables avoid guessing Unicode terminal display widths.
import DataValue
import JsonCodec
import PrettyText

PrettyTable :: [].{
	rows : DataValue -> Try(List(Dict(Str, DataValue)), [ExpectedRows])
	rows = |value| match value {
		Array(items) => items.map_try(
			|item| match item {
				Object(fields) => Ok(fields)
				_ => Err(ExpectedRows)
			},
		)
		_ => Err(ExpectedRows)
	}

	is_flat : List(Dict(Str, DataValue)) -> Bool
	is_flat = |items| items.all(
		|fields| fields.to_list().all(
			|(_, value)| match value {
				Array(_) | Object(_) => False
				_ => True
			},
		),
	)

	render : List(Dict(Str, DataValue)) -> Try(Str, [InvalidNumber(Str), TooDeep])
	render = |items| {
		encoded = JsonCodec.encode(Array(items.map(|fields| Object(fields))))?
		fields = items.fold(Dict.empty(), |merged, item| merged.insert_all(item))
		columns = DataValue.entries(fields).map(|(key, _)| key)
		match (items.is_empty(), columns.is_empty()) {
			(True, _) => Ok("(empty)\n")
			(False, True) => Ok(encoded.concat("\n"))
			(False, False) => {
				heading = line(columns.map(PrettyText.markdown))
				separator = line(List.repeat("---", columns.len()))
				body = items.map_try(
					|item| {
						cells = columns.map_try(
							|key| match item.get(key) {
								Ok(String(text)) => Ok(PrettyText.markdown(text))
								Ok(value) => JsonCodec.encode(value).map_ok(PrettyText.markdown)
								Err(_) => Ok("")
							},
						)?
						Ok(line(cells))
					},
				)?
				Ok("${heading}\n${separator}\n${Str.join_with(body, "\n")}\n")
			}
		}
	}
}

line : List(Str) -> Str
line = |cells| "| ${Str.join_with(cells, " | ")} |"

expect PrettyTable.rows(Array([Null])) == Err(ExpectedRows)
expect PrettyTable.rows(Object(Dict.empty())) == Err(ExpectedRows)
expect PrettyTable.render([]) == Ok("(empty)\n")
expect PrettyTable.render([Dict.empty(), Dict.empty()]) == Ok("[{},{}]\n")
expect PrettyTable.render([Dict.from_list([("name", String("Alex")), ("id", Number("1"))])]) == Ok("| id | name |\n| --- | --- |\n| 1 | Alex |\n")
expect PrettyTable.render([Dict.from_list([("b", Null)]), Dict.from_list([("a", Boolean(True))])]) == Ok("| a | b |\n| --- | --- |\n|  | null |\n| true |  |\n")
expect PrettyTable.render([Dict.from_list([("x", Number("bad"))])]) == Err(InvalidNumber("bad"))
expect PrettyTable.render([Dict.from_list([("x", String("<script>|\n"))])]) == Ok("| x |\n| --- |\n| &lt;script&gt;\\|\\\\u000a |\n")
expect PrettyTable.render([Dict.from_list([("é", String("😀"))])]) == Ok("| é |\n| --- |\n| 😀 |\n")
