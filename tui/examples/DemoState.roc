import tui.Tui

DemoState :: [].{
	State : {
		input : Tui.Editor.State,
		history : List(Str),
		done : Bool,
		scroll : U64,
		selected : [NoSelection, Selected(U64)],
		pointer : [NoPointer, At(U64, U64)],
		clicks : Tui.Clicks.State,
		menu : [NoMenu, Menu({ row : U64, choice : [Edit, Cancel] })],
	}
	empty : State
	empty = {
		input: Tui.Editor.empty,
		history: [],
		done: False,
		scroll: 0,
		selected: NoSelection,
		pointer: NoPointer,
		clicks: Tui.Clicks.empty,
		menu: NoMenu,
	}
	window : State -> { start : U64, rows : List(Str) }
	window = |state| {
		limit = state.history.len().minus_saturated(4)
		scroll = state.scroll.min(limit)
		end = state.history.len() - scroll
		start = end.minus_saturated(4)
		rows = state.history.sublist({ start, len: end - start })
		{ start, rows }
	}
	edit : State, U64 -> State
	edit = |state, row| match state.history.get(row) {
		Err(_) => state
		Ok(text) => {
			input = Tui.Editor.update(Tui.Editor.empty, Text(text))
			{ ..state, input, menu: NoMenu, clicks: Tui.Clicks.empty }
		}
	}
}
