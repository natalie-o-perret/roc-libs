import tui.Tui

Demo :: [].{
	State : { input : Tui.Editor.State, history : List(Str), done : Bool }
	empty : State
	empty = { input: Tui.Editor.empty, history: [], done: False }
	update : State, Tui.Keys.Key -> State
	update = |state, key| if (state.done) state else match key {
		Interrupt => { ..state, done: True }
		Enter => { ..state, input: Tui.Editor.empty, history: if (state.input.text == "") state.history else state.history.append(state.input.text).take_last(100) }
		_ => { ..state, input: Tui.Editor.update(state.input, key) }
	}
	frame : State -> Try(Tui.Screen.Frame, [InvalidSize, InvalidCursor])
	frame = |state| {
		input = Tui.Editor.view(state.input, 58)
		recent = state.history.take_last(10)
		lines = ["roc-libs TUI | enter: add line | ctrl-c: quit"].concat(recent).concat(List.repeat("", 10 - recent.len())).append("> ${input.text}")
		Tui.Screen.frame({ width: 60, height: 12 }, lines, At({ x: input.cursor + 2, y: 11 }))
	}
}

expect [Text("aé"), Left, Backspace, Text("b"), Enter].fold(Demo.empty, Demo.update).history == ["bé"]
expect [Interrupt, Text("ignored"), Enter].fold(Demo.empty, Demo.update).history == []
expect Demo.update({ ..Demo.empty, history: List.repeat("old", 100), input: { text: "new", cursor: 3 } }, Enter).history == List.repeat("old", 99).append("new")
