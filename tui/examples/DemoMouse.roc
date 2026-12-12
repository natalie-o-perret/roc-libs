import tui.Tui
import DemoState

DemoMouse :: [].{
	receive : DemoState.State, Tui.Mouse.Event, U64 -> DemoState.State
	receive = |state, event, now| {
		click = Tui.Clicks.update(state.clicks, event, now, 400)
		pointed = { ..state, pointer: At(event.x, event.y), clicks: click.state }
		match (event.x < 60 and event.y < 12, event.action, event.button) {
			(False, _, _) => pointed
			(True, Press, Primary) => primary(pointed, event, click.click)
			(True, Press, Secondary) => context(pointed, event)
			(True, Press, WheelUp) => wheel(pointed, event, True)
			(True, Press, WheelDown) => wheel(pointed, event, False)
			(True, Move, Primary) if event.y == 11 and event.x >= 2 => place(pointed, event)
			_ => pointed
		}
	}
}

primary : DemoState.State, Tui.Mouse.Event, [NoClick, Single, Double] -> DemoState.State
primary = |state, event, click| match (state.menu, event.y) {
	(Menu(menu), 10) if event.x < 8 => DemoState.edit(state, menu.row)
	(Menu(_), 10) if event.x >= 9 and event.x < 19 => { ..state, menu: NoMenu }
	_ => select({ ..state, menu: NoMenu }, event, click)
}

select : DemoState.State, Tui.Mouse.Event, [NoClick, Single, Double] -> DemoState.State
select = |state, event, click| match event.y {
	11 if event.x >= 2 => place(state, event)
	_ if hit_row(event) => row(state, event, click)
	_ => state
}

row : DemoState.State, Tui.Mouse.Event, [NoClick, Single, Double] -> DemoState.State
row = |state, event, click| {
	index = row_index(state, event)
	match (index < state.history.len(), click) {
		(False, _) => { ..state, selected: NoSelection }
		(True, Double) => DemoState.edit({ ..state, selected: Selected(index) }, index)
		_ => { ..state, selected: Selected(index) }
	}
}

context : DemoState.State, Tui.Mouse.Event -> DemoState.State
context = |state, event| {
	index = row_index(state, event)
	match (hit_row(event), index < state.history.len()) {
		(True, True) => { ..state, selected: Selected(index), menu: Menu({ row: index, choice: Edit }) }
		_ => { ..state, menu: NoMenu }
	}
}

hit_row : Tui.Mouse.Event -> Bool
hit_row = |event| event.y >= 5 and event.y < 9 and event.x > 0 and event.x < 59

row_index : DemoState.State, Tui.Mouse.Event -> U64
row_index = |state, event| DemoState.window(state).start + event.y.minus_saturated(5)

place : DemoState.State, Tui.Mouse.Event -> DemoState.State
place = |state, event| {
	input = Tui.Editor.click(state.input, 58, event.x - 2)
	{ ..state, input }
}

wheel : DemoState.State, Tui.Mouse.Event, Bool -> DemoState.State
wheel = |state, event, up| match (event.y >= 2 and event.y < 10, up) {
	(True, True) => {
		limit = state.history.len().minus_saturated(4)
		scroll = (state.scroll.min(limit) + 1).min(limit)
		{ ..state, scroll }
	}
	(True, False) => { ..state, scroll: state.scroll.minus_saturated(1) }
	_ => state
}

click = { x: 3, y: 5, button: Primary, action: Press, shift: False, alt: False, ctrl: False }

history = { ..DemoState.empty, history: ["a", "b", "c", "d", "e"] }

clicked = DemoMouse.receive(history, click, 100)

right = DemoMouse.receive(history, { ..click, button: Secondary }, 100)
expect clicked.selected == Selected(1)
expect DemoMouse.receive(history, { ..click, button: WheelUp }, 100).scroll == 1
expect DemoState.window(DemoMouse.receive(history, { ..click, button: WheelUp }, 100)).rows == ["a", "b", "c", "d"]
expect DemoMouse.receive({ ..history, scroll: 1 }, { ..click, button: WheelDown }, 100).scroll == 0
expect DemoMouse.receive({ ..DemoState.empty, input: { text: "abc", cursor: 3 } }, { ..click, y: 11 }, 100).input.cursor == 1
expect DemoMouse.receive(history, { ..click, x: U64.highest }, 100).selected == NoSelection
expect DemoMouse.receive(history, { ..click, action: Move }, 100).pointer == At(3, 5)
expect DemoMouse.receive(clicked, click, 200).input == { text: "b", cursor: 1 }
expect DemoMouse.receive(DemoMouse.receive(clicked, { ..click, action: Release }, 110), click, 200).input.text == "b"
expect right.menu == Menu({ row: 1, choice: Edit })
expect DemoMouse.receive(right, { ..click, x: 1, y: 10 }, 150).input.text == "b"
expect DemoMouse.receive(right, { ..click, x: 10, y: 10 }, 150).menu == NoMenu
expect DemoMouse.receive(history, { ..click, x: 0, button: Secondary }, 100).menu == NoMenu
