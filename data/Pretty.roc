## Pure tree and table rendering for decoded data.
import DataValue
import PrettyTree
import PrettyTable
import PrettyRecords
import PrettyGron
import PrettyCsv

Pretty :: [].{

	## Flat record arrays become Markdown tables, other values become trees.
	render : DataValue -> Try(Str, [InvalidNumber(Str), TooDeep])
	render = |value| match PrettyTable.rows(value) {
		Ok(rows) if PrettyTable.is_flat(rows) => PrettyTable.render(rows)
		_ => PrettyTree.render(value)
	}

	tree : DataValue -> Try(Str, [InvalidNumber(Str), TooDeep])
	tree = PrettyTree.render

	## Explicit tables also accept nested JSON values in cells.
	table : DataValue -> Try(Str, [ExpectedRows, InvalidNumber(Str), TooDeep])
	table = |value| PrettyTable.render(PrettyTable.rows(value)?)

	ndjson : DataValue -> Try(Str, [InvalidNumber(Str), TooDeep])
	ndjson = PrettyRecords.ndjson
	lines : DataValue -> Try(Str, [ExpectedScalars, InvalidNumber(Str), TooDeep])
	lines = PrettyRecords.lines
	gron : DataValue -> Try(Str, [InvalidNumber(Str), TooDeep])
	gron = PrettyGron.render
	csv : DataValue -> Try(Str, [ExpectedRows, InvalidNumber(Str), TooDeep])
	csv = PrettyCsv.render
}

expect Pretty.render(Array([Object(Dict.from_list([("id", Number("1"))]))])) == Ok("| id |\n| --- |\n| 1 |\n")
expect Pretty.render(Object(Dict.from_list([("id", Number("1"))]))) == Ok("└── \"id\": 1\n")
expect Pretty.table(Null) == Err(ExpectedRows)
expect Pretty.tree(Array([])) == Ok("[]\n")
expect Pretty.render(Array([Object(Dict.from_list([("x", Array([Null]))]))])) == Ok("└── [0]\n    └── \"x\"\n        └── [0]: null\n")
expect Pretty.table(Array([Object(Dict.from_list([("x", Array([Null]))]))])) == Ok("| x |\n| --- |\n| \\[null\\] |\n")
expect Pretty.table(Array([Object(Dict.empty()), Null])) == Err(ExpectedRows)
