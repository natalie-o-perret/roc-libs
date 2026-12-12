import tui.Tui
import DemoModel

Demo :: [].{
	State : DemoModel.State
	empty : State
	empty = DemoModel.empty
	update : State, Tui.Keys.Key -> State
	update = DemoModel.update
	frame : State -> Try(Tui.Screen.Frame, [InvalidSize, InvalidCursor, InvalidColumns, InvalidRow, TableTooTall])
	frame = |state| {
		input = Tui.Editor.view(state.input, 58)
		window = DemoModel.window(state)
		recent = window.rows
		rows = List.repeat("", 4).map_with_index(
			|_, index| {
				number = if (index < recent.len()) (window.start + index + 1).to_str() else ""
				selected = state.selected == Selected(window.start + index)
				[Tui.Style.span(number, if (selected) { fg: White, bg: Blue } else { fg: Indexed(244) }), Tui.Style.span(recent.get(index).ok_or(""), if (selected) { fg: White, bg: Blue } else { fg: Green })]
			},
		)
		table = Tui.Table.solid([{ title: "#", width: 4, align: Right }, { title: "Message", width: 49 }], rows)?
		banner = Tui.Style.gradient(" roc-libs | colours + tables ", (80, 180, 255), (255, 80, 180)).concat([Tui.Style.span(" mouse ${Str.repeat(" ", 24)}", { fg: White, bg: Blue, bold: True })])
		palette = [Tui.Style.span("ANSI ", { fg: Red }), Tui.Style.span("256 ", { fg: Indexed(208) }), Tui.Style.span("RGB ", { fg: Rgb(80, 180, 255) }), Tui.Style.span("| click / wheel | enter adds | ctrl-c quits", {})]
		pointer = match state.pointer {
			NoPointer => "-"
			At(x, y) => "${x.to_str()},${y.to_str()}"
		}
		selection = match state.selected {
			NoSelection => "-"
			Selected(index) => (index + 1).to_str()
		}
		footer = [Tui.Style.span("Rows: ${state.history.len().to_str()}/100 | mouse: ${pointer} | selected: ${selection}", { fg: Yellow })]
		lines = [banner, palette].concat(table).append(footer).append([Tui.Style.span("> ${input.text}", { fg: Green })])
		Tui.Screen.styled_frame({ width: 60, height: 12 }, lines, At({ x: input.cursor + 2, y: 11 }))
	}
}

expect [Text("aé"), Left, Backspace, Text("b"), Enter].fold(Demo.empty, Demo.update).history == ["bé"]
expect [Interrupt, Text("ignored"), Enter].fold(Demo.empty, Demo.update).history == []
expect Demo.update({ ..Demo.empty, history: List.repeat("old", 100), input: { text: "new", cursor: 3 } }, Enter).history == List.repeat("old", 99).append("new")
