import tui.Tui
import DemoModel

Demo :: [].{
	State : DemoModel.State
	empty : State
	empty = DemoModel.empty
	update : State, Tui.Keys.Key, U64 -> State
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
				(number_style, message_style) = row_styles(selected)
				message = recent.get(index).ok_or("")
				[Tui.Style.span(number, number_style), Tui.Style.span(message, message_style)]
			},
		)
		columns : List(Tui.Table.Column)
		columns = [{ title: "#", width: 4, align: Right }, { title: "Message", width: 49 }]
		table = Tui.Table.solid(columns, rows)?
		title = Tui.Style.gradient(" roc-libs | colours + tables ", (80, 180, 255), (255, 80, 180))
		mouse_label = Tui.Style.span(" mouse ${Str.repeat(" ", 24)}", { fg: White, bg: Blue, bold: True })
		banner = title.append(mouse_label)
		palette = [
			Tui.Style.span("ANSI ", { fg: Red }),
			Tui.Style.span("256 ", { fg: Indexed(208) }),
			Tui.Style.span("RGB ", { fg: Rgb(80, 180, 255) }),
			Tui.Style.span("| up/down rows | tab actions | ctrl-c quits", {}),
		]
		pointer = match state.pointer {
			NoPointer => "-"
			At(x, y) => "${x.to_str()},${y.to_str()}"
		}
		selection = match state.selected {
			NoSelection => "-"
			Selected(index) => (index + 1).to_str()
		}
		footer = actions(state.menu, "Rows: ${state.history.len().to_str()}/100 | mouse: ${pointer} | selected: ${selection}")
		lines = [banner, palette]
			.concat(table)
			.append(footer)
			.append([Tui.Style.span("> ${input.text}", { fg: Green })])
		cursor = match state.menu {
			NoMenu => At({ x: input.cursor + 2, y: 11 })
			Menu(_) => Hidden
		}
		Tui.Screen.styled_frame({ width: 60, height: 12 }, lines, cursor)
	}
}

row_styles : Bool -> (Tui.Style.Config, Tui.Style.Config)
row_styles = |selected| match selected {
	True => ({ fg: White, bg: Blue }, { fg: White, bg: Blue })
	False => ({ fg: Indexed(244) }, { fg: Green })
}

actions : [NoMenu, Menu({ row : U64, choice : [Edit, Cancel] })], Str -> List(Tui.Style.Span)
actions = |menu, status| match menu {
	NoMenu => [Tui.Style.span(status, { fg: Yellow })]
	Menu(item) => {
		edit = Tui.Style.span("[ Edit ]", action_style(item.choice == Edit))
		cancel = Tui.Style.span("[ Cancel ]", action_style(item.choice == Cancel))
		hint = Tui.Style.span(" row ${(item.row + 1).to_str()} | Enter activates", { fg: Yellow })
		[edit, Tui.Style.span(" ", {}), cancel, hint]
	}
}

action_style : Bool -> Tui.Style.Config
action_style = |selected| match selected {
	True => { fg: White, bg: Blue, bold: True }
	False => { fg: White }
}

expect [Text("aé"), Left, Backspace, Text("b"), Enter].fold(Demo.empty, |state, key| Demo.update(state, key, 0)).history == ["bé"]
expect [Interrupt, Text("ignored"), Enter].fold(Demo.empty, |state, key| Demo.update(state, key, 0)).history == []
expect Demo.update({ ..Demo.empty, history: List.repeat("old", 100), input: { text: "new", cursor: 3 } }, Enter, 0).history == List.repeat("old", 99).append("new")
