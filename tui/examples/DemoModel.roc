import tui.Tui
import DemoState
import DemoMouse

DemoModel :: [].{
	State : DemoState.State
	empty : State
	empty = DemoState.empty
	window : State -> { start : U64, rows : List(Str) }
	window = DemoState.window
	update : State, Tui.Keys.Key, U64 -> State
	update = |state, key, now| match (state.done, key) {
		(True, _) => state
		(False, Mouse(event)) => DemoMouse.receive(state, event, now)
		_ => keyboard({ ..state, clicks: Tui.Clicks.empty }, key)
	}
}

keyboard : DemoModel.State, Tui.Keys.Key -> DemoModel.State
keyboard = |state, key| match (state.menu, key) {
	(Menu(_), Escape) => { ..state, menu: NoMenu }
	(Menu(_), Tab) => { ..state, menu: NoMenu }
	(Menu(menu), Up) | (Menu(menu), Left) => { ..state, menu: Menu({ ..menu, choice: Edit }) }
	(Menu(menu), Down) | (Menu(menu), Right) => { ..state, menu: Menu({ ..menu, choice: Cancel }) }
	(Menu(menu), Enter) => activate(state, menu.row, menu.choice)
	(_, Interrupt) => { ..state, done: True }
	(_, Up) => navigate(state, Up)
	(_, Down) => navigate(state, Down)
	(_, Enter) => submit(state)
	(_, Tab) => open_actions(state)
	_ => { ..state, input: Tui.Editor.update(state.input, key), menu: NoMenu }
}

open_actions : DemoModel.State -> DemoModel.State
open_actions = |state| match state.selected {
	NoSelection => state
	Selected(row) => { ..state, menu: Menu({ row, choice: Edit }) }
}

activate : DemoModel.State, U64, [Edit, Cancel] -> DemoModel.State
activate = |state, row, choice| match choice {
	Edit => DemoState.edit(state, row)
	Cancel => { ..state, menu: NoMenu }
}

submit : DemoModel.State -> DemoModel.State
submit = |state| {
	history = match state.input.text {
		"" => state.history
		text => state.history.append(text).take_last(100)
	}
	{ ..state, input: Tui.Editor.empty, history, scroll: 0, selected: NoSelection }
}

navigate : DemoModel.State, [Up, Down] -> DemoModel.State
navigate = |state, direction| match state.history.len() {
	0 => state
	count => {
		view = DemoState.window(state)
		index = match (state.selected, direction) {
			(NoSelection, Up) => view.start + view.rows.len() - 1
			(NoSelection, Down) => view.start
			(Selected(at), Up) => at.min(count - 1).minus_saturated(1)
			(Selected(at), Down) => (at.min(count - 1) + 1).min(count - 1)
		}
		start = match index {
			at if at < view.start => at
			at if at >= view.start + 4 => at - 3
			_ => view.start
		}
		limit = count.minus_saturated(4)
		{ ..state, selected: Selected(index), scroll: limit - start.min(limit) }
	}
}

history = { ..DemoModel.empty, history: ["a", "b", "c", "d", "e"] }

menu = { ..history, menu: Menu({ row: 1, choice: Edit }) }
expect DemoModel.update(DemoModel.empty, Up, 0) == DemoModel.empty
expect DemoModel.update(history, Up, 0).selected == Selected(4)
expect DemoModel.update(history, Down, 0).selected == Selected(1)
expect DemoModel.update({ ..history, selected: Selected(1) }, Up, 0).scroll == 1
expect DemoModel.update({ ..history, selected: Selected(3), scroll: 1 }, Down, 0).scroll == 0
expect List.repeat(Up, 100).fold(history, |state, key| DemoModel.update(state, key, 0)).selected == Selected(0)
expect List.repeat(Down, 100).fold(history, |state, key| DemoModel.update(state, key, 0)).selected == Selected(4)
expect DemoModel.update({ ..history, input: { text: "abc", cursor: 1 } }, Left, 0).input.cursor == 0
expect DemoModel.update({ ..history, input: { text: "abc", cursor: 1 } }, Right, 0).input.cursor == 2
expect DemoModel.update(menu, Enter, 0).input.text == "b"
expect DemoModel.update(DemoModel.update(menu, Right, 0), Enter, 0).menu == NoMenu
expect DemoModel.update(DemoModel.update(menu, Down, 0), Enter, 0).input.text == ""
expect DemoModel.update({ ..history, selected: Selected(1) }, Tab, 0).menu == Menu({ row: 1, choice: Edit })
