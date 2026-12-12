import Style
import Text

Table :: [].{
	Column := { title : Str, width : U64, align : [Left, Right] ?? Left }

	## A fixed-width ASCII grid, with styled cells and bold column headings.
	view : List(Column), List(List(Style.Span)) -> Try(List(List(Style.Span)), [InvalidColumns, InvalidRow, TableTooTall])
	view = |columns, rows| {
		_ = (if (!columns.is_empty() and columns.len() <= 128 and columns.all(|column| column.width > 0 and column.width <= 512)) Ok({}) else Err(InvalidColumns))?
		width = columns.fold(1, |total, column| total + column.width + 3)
		_ = (if (width <= 512) Ok({}) else Err(InvalidColumns))?
		_ = (if (rows.len() <= 252) Ok({}) else Err(TableTooTall))?
		_ = (if (rows.all(|row| row.len() == columns.len())) Ok({}) else Err(InvalidRow))?
		border = [Style.span("+${Str.join_with(columns.map(|column| Str.repeat("-", column.width + 2)), "+")}+", {})]
		header = line(columns, columns.map(|column| Style.span(column.title, { bold: True })))
		out = [border, header, border].concat(rows.map(|row| line(columns, row)))
		Ok(if (rows.is_empty()) out else out.append(border))
	}
}

line : List(Table.Column), List(Style.Span) -> List(Style.Span)
line = |columns, row| columns.map_with_index(
	|column, index| {
		cell = row.get(index).ok_or(Style.span("", {}))
		text = Str.from_utf8_lossy(Str.to_utf8(Text.cells(cell.text)).take_first(column.width))
		pad = Str.repeat(" ", column.width - text.count_utf8_bytes())
		[Style.span(if (index == 0) "| " else " | ", {}), { ..cell, text: if (column.align == Right) pad.concat(text) else text.concat(pad) }]
	},
).fold([], |out, cells| out.concat(cells)).append(Style.span(" |", {}))

columns : List(Table.Column)
columns = [{ title: "Name", width: 4 }, { title: "N", width: 2, align: Right }]
expect Table.view(columns, [[Style.span("alice", {}), Style.span("7", {})]]).map_ok(|rows| rows.map(|row| Str.join_with(row.map(|cell| cell.text), ""))) == Ok(["+------+----+", "| Name |  N |", "+------+----+", "| alic |  7 |", "+------+----+"])
expect Table.view([], []) == Err(InvalidColumns)
expect Table.view([{ title: "", width: 0 }], []) == Err(InvalidColumns)
expect Table.view([{ title: "", width: U64.highest }], []) == Err(InvalidColumns)
expect Table.view([{ title: "", width: 509 }], []) == Err(InvalidColumns)
expect Table.view(columns, [[]]) == Err(InvalidRow)
expect Table.view(columns, List.repeat([], 253)) == Err(TableTooTall)
expect Table.view(columns, []).map_ok(List.len) == Ok(3)
expect Table.view([{ title: "x", width: 1 }], [[Style.span("é\u(001b)", { fg: Red })]]).map_ok(|rows| rows.get(3).map_ok(|row| Style.line(row, 5))) == Ok(Ok("| \u(001b)[0;31;49m?\u(001b)[0m |"))
expect Table.view(columns, [[Style.span("a", {}), Style.span("b", {}), Style.span("extra", {})]]) == Err(InvalidRow)
expect Table.view([{ title: "", width: 508 }], List.repeat([Style.span("", {})], 252)).map_ok(|rows| rows.len() == 256 and rows.all(|row| row.fold(0, |width, cell| width + cell.text.count_utf8_bytes()) == 512)) == Ok(True)
