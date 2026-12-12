import Style
import Text

Table :: [].{
	Column := { title : Str, width : U64, align : [Left, Right] ?? Left }

	## A fixed-width ASCII grid, with styled cells and bold column headings.
	view : List(Column), List(List(Style.Span)) -> Try(List(List(Style.Span)), [InvalidColumns, InvalidRow, TableTooTall])
	view = |columns, rows| draw(columns, rows, False)

	## Solid Unicode box borders, using one terminal column per border glyph.
	solid : List(Column), List(List(Style.Span)) -> Try(List(List(Style.Span)), [InvalidColumns, InvalidRow, TableTooTall])
	solid = |columns, rows| draw(columns, rows, True)
}

draw : List(Table.Column), List(List(Style.Span)), Bool -> Try(List(List(Style.Span)), [InvalidColumns, InvalidRow, TableTooTall])
draw = |columns, rows, solid| {
	if columns.is_empty() or columns.len() > 128 {
		return Err(InvalidColumns)
	}
	if columns.any(|column| column.width == 0 or column.width > 512) {
		return Err(InvalidColumns)
	}
	width = columns.fold(1, |total, column| total + column.width + 3)
	if width > 512 {
		return Err(InvalidColumns)
	}
	if rows.len() > 252 {
		return Err(TableTooTall)
	}
	if rows.any(|row| row.len() != columns.len()) {
		return Err(InvalidRow)
	}
	horizontal = if (solid) "─" else "-"
	sections = columns.map(|column| Str.repeat(horizontal, column.width + 2))
	border = |left, joint, right| {
		middle = Str.join_with(sections, joint)
		[Style.span("${left}${middle}${right}", {})]
	}
	top = if (solid) border("┌", "┬", "┐") else border("+", "+", "+")
	middle = if (solid) border("├", "┼", "┤") else border("+", "+", "+")
	bottom = if (solid) border("└", "┴", "┘") else border("+", "+", "+")
	edge = if (solid) "│" else "|"
	header = line(columns, columns.map(|column| Style.span(column.title, { bold: True })), edge)
	if rows.is_empty() {
		return Ok([top, header, bottom])
	}
	lines = [top, header, middle]
		.concat(rows.map(|row| line(columns, row, edge)))
		.append(bottom)
	Ok(lines)
}

line : List(Table.Column), List(Style.Span), Str -> List(Style.Span)
line = |columns, row, edge| columns.map_with_index(
	|column, index| {
		cell = row.get(index).ok_or(Style.span("", {}))
		cells = Text.cells(cell.text).take_first(column.width)
		text = Str.join_with(cells, "")
		pad = Str.repeat(" ", column.width - cells.len())
		[Style.span(if (index == 0) "${edge} " else " ${edge} ", {}), { ..cell, text: if (column.align == Right) pad.concat(text) else text.concat(pad) }]
	},
).fold([], |out, cells| out.concat(cells)).append(Style.span(" ${edge}", {}))

columns : List(Table.Column)
columns = [{ title: "Name", width: 4 }, { title: "N", width: 2, align: Right }]
expect Table.view(columns, [[Style.span("alice", {}), Style.span("7", {})]]).map_ok(|rows| rows.map(|row| Str.join_with(row.map(|cell| cell.text), ""))) == Ok(["+------+----+", "| Name |  N |", "+------+----+", "| alic |  7 |", "+------+----+"])
expect Table.view([], []) == Err(InvalidColumns)
expect Table.view([], List.repeat([], 253)) == Err(InvalidColumns)
expect Table.view([{ title: "", width: 0 }], []) == Err(InvalidColumns)
expect Table.view([{ title: "", width: U64.highest }], []) == Err(InvalidColumns)
expect Table.view([{ title: "", width: 509 }], []) == Err(InvalidColumns)
expect Table.view(columns, [[]]) == Err(InvalidRow)
expect Table.view(columns, List.repeat([], 253)) == Err(TableTooTall)
expect Table.view(columns, []).map_ok(List.len) == Ok(3)
expect Table.view([{ title: "x", width: 1 }], [[Style.span("é\u(001b)", { fg: Red })]]).map_ok(|rows| rows.get(3).map_ok(|row| Style.line(row, 5))) == Ok(Ok("| \u(001b)[0;31;49m?\u(001b)[0m |"))
expect Table.view(columns, [[Style.span("a", {}), Style.span("b", {}), Style.span("extra", {})]]) == Err(InvalidRow)
expect Table.view([{ title: "", width: 508 }], List.repeat([Style.span("", {})], 252)).map_ok(|rows| rows.len() == 256 and rows.all(|row| row.fold(0, |width, cell| width + cell.text.count_utf8_bytes()) == 512)) == Ok(True)
expect Table.solid(columns, [[Style.span("alice", {}), Style.span("7", {})]]).map_ok(|rows| rows.map(|row| Str.join_with(row.map(|cell| cell.text), ""))) == Ok(["┌──────┬────┐", "│ Name │  N │", "├──────┼────┤", "│ alic │  7 │", "└──────┴────┘"])
expect Table.solid([{ title: "x", width: 1 }], []).map_ok(|rows| rows.map(|row| Str.join_with(row.map(|cell| cell.text), ""))) == Ok(["┌───┐", "│ x │", "└───┘"])
expect Table.solid([{ title: "x", width: 1 }], [[Style.span("│x", {})]]).map_ok(|rows| rows.get(3).map_ok(|row| Style.line(row, 5))) == Ok(Ok("│ │ │"))
expect Table.solid([{ title: "", width: 508 }], [[Style.span("", {})]]).map_ok(|rows| rows.all(|row| row.fold(0, |width, cell| width + Text.chars(cell.text).len()) == 512) and rows.first().map_ok(|row| Style.line(row, 512)) == Ok("┌${Str.repeat("─", 510)}┐")) == Ok(True)
