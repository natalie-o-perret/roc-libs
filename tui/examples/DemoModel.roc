import tui.Tui

DemoModel :: [].{
	State : { input : Tui.Editor.State, history : List(Str), done : Bool, scroll : U64, selected : [NoSelection, Selected(U64)], pointer : [NoPointer, At(U64, U64)] }
	empty : State
	empty = { input: Tui.Editor.empty, history: [], done: False, scroll: 0, selected: NoSelection, pointer: NoPointer }
	update : State, Tui.Keys.Key -> State
	update = |state, key| if (state.done) state else match key {
		Interrupt => { ..state, done: True }
		Enter => { ..state, input: Tui.Editor.empty, history: if (state.input.text == "") state.history else state.history.append(state.input.text).take_last(100), scroll: 0, selected: NoSelection }
		Mouse(event) => mouse(state, event)
		_ => { ..state, input: Tui.Editor.update(state.input, key) }
	}
	window : State -> { start : U64, rows : List(Str) }
	window = |state| {
		end = state.history.len() - state.scroll.min(state.history.len().minus_saturated(4))
		start = end.minus_saturated(4)
		{ start, rows: state.history.sublist({ start, len: end - start }) }
	}
}

mouse : DemoModel.State, Tui.Mouse.Event -> DemoModel.State
mouse = |state, event| {
	pointed = { ..state, pointer: At(event.x, event.y) }
	limit = state.history.len().minus_saturated(4)
	if event.x >= 60 or event.y >= 12 {
		return pointed
	}
	if event.button == Primary and event.action != Release and event.y == 11 and event.x >= 2 {
		return { ..pointed, input: Tui.Editor.click(state.input, 58, event.x - 2) }
	}
	if event.action != Press {
		return pointed
	}
	match event.button {
		WheelUp if event.y >= 2 and event.y < 10 => { ..pointed, scroll: (state.scroll.min(limit) + 1).min(limit) }
		WheelDown if event.y >= 2 and event.y < 10 => { ..pointed, scroll: state.scroll.minus_saturated(1) }
		Primary if event.x > 0 and event.x < 59 and event.y >= 5 and event.y < 9 => {
			index = DemoModel.window(state).start + event.y - 5
			{ ..pointed, selected: if (index < state.history.len()) Selected(index) else NoSelection }
		}
		_ => pointed
	}
}

click = { x: 3, y: 5, button: Primary, action: Press, shift: False, alt: False, ctrl: False }

history = { ..DemoModel.empty, history: ["a", "b", "c", "d", "e"] }
expect mouse(history, click).selected == Selected(1)
expect mouse(history, { ..click, button: WheelUp }).scroll == 1
expect DemoModel.window(mouse(history, { ..click, button: WheelUp })).rows == ["a", "b", "c", "d"]
expect mouse({ ..history, scroll: 1 }, { ..click, button: WheelDown }).scroll == 0
expect mouse({ ..DemoModel.empty, input: { text: "abc", cursor: 3 } }, { ..click, y: 11 }).input.cursor == 1
expect mouse(history, { ..click, x: U64.highest }).selected == NoSelection
expect mouse(history, { ..click, action: Move }).pointer == At(3, 5)
